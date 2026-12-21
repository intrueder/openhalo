import 'dart:async';
import 'dart:typed_data';

import 'command_types.dart';
import 'commands.dart';
import 'crypto.dart';
import 'device_state.dart';
import 'errors.dart';
import 'events.dart';
import 'frame.dart';
import 'opcodes.dart';
import 'transport.dart';

enum Sh2Traffic { command, reply, event }

/// One connection to a SmartHalo 2: handshake, authentication, commands and replies.
///
/// The order on a new connection is [establishLink], then [authenticate]. The device drops a
/// central that has not authenticated about 60 seconds after connecting.
class Sh2Session {
  Sh2Session(this._transport, {this.replyTimeout = const Duration(seconds: 8), this.onTraffic}) {
    _subscription = _transport.notifications.listen(_onNotification, onDone: _onClosed);
  }

  final Sh2Transport _transport;
  final Duration replyTimeout;

  /// Called with every plaintext message: commands going out, replies and events coming in.
  /// For a live log; password commands arrive with their arguments removed.
  final void Function(Sh2Traffic kind, Uint8List message)? onTraffic;

  late final StreamSubscription<Sh2Notification> _subscription;
  final _downSlots = List<Uint8List?>.filled(4, null);
  final _upSlots = List<Uint8List?>.filled(4, null);
  final _events = StreamController<Uint8List>.broadcast();
  Completer<Uint8List>? _pending;

  /// The reply of a command that timed out, which may still come.
  Completer<Uint8List>? _stale;
  Future<void> _queue = Future.value();
  LinkKeys? _keys;
  bool _closed = false;

  /// Whether the last [authenticate] succeeded on this connection.
  bool get authenticated => _authenticated;
  bool _authenticated = false;

  /// Unsolicited messages from the device, decrypted. The first byte is the service.
  Stream<Uint8List> get events => _events.stream;

  void _onNotification(Sh2Notification n) {
    final down = Sh2Frame.downPayload.indexOf(n.characteristic);
    if (down >= 0) {
      _downSlots[down] = n.value;
      return;
    }
    final up = Sh2Frame.upPayload.indexOf(n.characteristic);
    if (up >= 0) {
      _upSlots[up] = n.value;
      return;
    }
    if (n.characteristic == Sh2Frame.downControl) {
      final pending = _pending;
      _pending = null;
      try {
        final reply = Sh2Frame.decode(n.value, _downSlots, _keys);
        onTraffic?.call(Sh2Traffic.reply, reply);
        pending?.complete(reply);
      } on Sh2Exception catch (e) {
        pending?.completeError(e);
      } finally {
        _downSlots.fillRange(0, 4, null);
      }
    } else if (n.characteristic == Sh2Frame.upControl) {
      try {
        final event = Sh2Frame.decode(n.value, _upSlots, _keys);
        onTraffic?.call(Sh2Traffic.event, event);
        _events.add(event);
      } on Sh2Exception {
        // An event that does not decode carries nothing we could act on.
      } finally {
        _upSlots.fillRange(0, 4, null);
      }
    }
  }

  void _onClosed() {
    _closed = true;
    _pending?.completeError(Sh2LinkException(Sh2LinkException.lostMessage));
    _pending = null;
    _events.close();
  }

  /// Stops listening. Does not disconnect the transport.
  Future<void> close() async {
    await _subscription.cancel();
    if (!_closed) _onClosed();
  }

  /// Sends one command and returns the reply, return code included. Commands run one at a time.
  /// [encrypted] defaults to whether the link keys are set. After a timeout, the next command
  /// first waits up to [replyTimeout] for the late reply, so that it is not mistaken for its own.
  Future<Uint8List> transceive(Uint8List command, {bool? encrypted, String step = 'command'}) {
    final result = _queue.then((_) => _transceive(command, encrypted ?? _keys != null, step));
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<Uint8List> _transceive(Uint8List command, bool encrypted, String step) async {
    await _dropStaleReply();
    if (_closed) throw Sh2LinkException(Sh2LinkException.lostMessage);
    if (encrypted && _keys == null) throw Sh2ProtocolException('$step needs the handshake first');
    final frame = Sh2Frame.encode(command, encrypted ? _keys : null);
    final secret =
        command.length > 2 &&
        command[0] == Sh2Service.auth &&
        (command[1] == Sh2AuthOp.authenticate || command[1] == Sh2AuthOp.setPassword);
    onTraffic?.call(Sh2Traffic.command, secret ? command.sublist(0, 2) : command);
    final pending = _pending = Completer<Uint8List>();
    // A link that closes while the frame is still being written fails [pending] before anything
    // awaits it, which would be an uncaught error. The failure still reaches the caller: through
    // the await below, or as the write's own error.
    pending.future.ignore();
    var timedOut = false;
    _downSlots.fillRange(0, 4, null);
    try {
      for (var i = 0; i < frame.chunks.length; i++) {
        await _transport.write(Sh2Frame.downPayload[i], frame.chunks[i]);
      }
      await _transport.write(Sh2Frame.downControl, frame.control);
      final reply = await pending.future.timeout(
        replyTimeout,
        onTimeout: () {
          timedOut = true;
          throw Sh2TimeoutException(step);
        },
      );
      if (reply.isEmpty) throw Sh2ProtocolException('$step: empty reply');
      return reply;
    } finally {
      if (identical(_pending, pending)) {
        if (timedOut) {
          _stale = pending;
        } else {
          _pending = null;
        }
      }
    }
  }

  /// The protocol has no request ids, so a reply that comes after its timeout would be taken for
  /// the reply to the next command. Waits up to [replyTimeout] for it and drops it.
  Future<void> _dropStaleReply() async {
    final stale = _stale;
    if (stale == null) return;
    _stale = null;
    try {
      await stale.future.timeout(replyTimeout);
    } on Object {
      // No reply at all, a broken one, or a lost link: nothing to drop.
    }
    if (identical(_pending, stale)) _pending = null;
  }

  /// Sends an encrypted command and throws [Sh2CommandException] unless the device answers OK.
  Future<Uint8List> send(Uint8List command, {String step = 'command'}) async {
    final reply = await transceive(command, step: step);
    if (reply[0] != ReturnCode.ok) throw Sh2CommandException(step, reply[0]);
    return reply;
  }

  /// Agrees on the link keys. Afterwards every frame is encrypted.
  Future<void> establishLink() async {
    final r = await transceive(
      Sh2Commands.getPeripheralPublicKey(),
      encrypted: false,
      step: 'getPeripheralPublicKey',
    );
    if (r[0] != ReturnCode.ok) throw Sh2CommandException('getPeripheralPublicKey', r[0]);
    if (r.length < 69) throw Sh2ProtocolException('getPeripheralPublicKey: reply too short');
    final pair = Sh2Crypto.generateKeyPair();
    // The device encrypts its reply to setCentralPublicKey already, so the keys go in first;
    // the request itself is cleartext.
    _keys = Sh2Crypto.deriveKeys(pair, r.sublist(1, 65), r.sublist(65, 69));
    _authenticated = false;
    final r2 = await transceive(
      Sh2Commands.setCentralPublicKey(pair.publicXY),
      encrypted: false,
      step: 'setCentralPublicKey',
    );
    if (r2[0] != ReturnCode.ok) throw Sh2CommandException('setCentralPublicKey', r2[0]);
  }

  /// Tries [password]; an un-paired device accepts the empty password. Returns false when the
  /// device rejects it, which costs nothing: another password can be tried on the same link.
  Future<bool> authenticate(List<int> password) async {
    final r = await transceive(Sh2Commands.authenticate(password), step: 'authenticate');
    if (r[0] == ReturnCode.ok) return _authenticated = true;
    if (r[0] == ReturnCode.fail) return false;
    throw Sh2CommandException('authenticate', r[0]);
  }

  /// Stores a new 32-byte password on the device. Needs an authenticated session.
  Future<void> setPassword(List<int> password) async {
    if (password.length != 32) throw ArgumentError('the password must be 32 bytes');
    await send(Sh2Commands.setPassword(password), step: 'setPassword');
  }

  /// Erases the device's password without knowing it. Call it on a new connection, before
  /// [establishLink]. The old password keeps working until the device reboots; after the reboot
  /// the device accepts the empty password.
  Future<void> resetPassword() async {
    if (_keys != null) throw Sh2ProtocolException('resetPassword must run before the handshake');
    final r = await transceive(Sh2Commands.getSeed(), encrypted: false, step: 'getSeed');
    if (r[0] != ReturnCode.ok) throw Sh2CommandException('getSeed', r[0]);
    if (r.length < 5) throw Sh2ProtocolException('getSeed: reply too short');
    // The seed changes on every getSeed, so the challenge uses this one.
    final challenge = Sh2Crypto.resetChallenge(r.sublist(1, 5));
    final r2 = await transceive(
      Sh2Commands.resetPassword(challenge),
      encrypted: false,
      step: 'resetPassword',
    );
    if (r2[0] != ReturnCode.ok) throw Sh2CommandException('resetPassword', r2[0]);
  }

  /// Firmware and bootloader versions, such as "2.2.5.0".
  Future<({String firmware, String bootloader})> getVersions() async {
    final r = await send(Sh2Commands.getVersions(), step: 'getVersions');
    if (r.length < 9) throw Sh2ProtocolException('getVersions: reply too short');
    return (firmware: r.sublist(1, 5).join('.'), bootloader: r.sublist(5, 9).join('.'));
  }

  Future<DeviceState> getState() async {
    final r = await send(Sh2Commands.getState(), step: 'getState');
    return DeviceState.parse(r) ?? (throw Sh2ProtocolException('getState: reply too short'));
  }

  /// Stores the alarm configuration; see [Sh2Commands.alarmConfigure].
  Future<void> configureAlarm({
    required bool armed,
    required TapCode tapCode,
    bool vigilant = false,
  }) async {
    final r = await send(Sh2Commands.alarmGetSeed(), step: 'alarmGetSeed');
    if (r.length < 5) throw Sh2ProtocolException('alarmGetSeed: reply too short');
    await send(
      Sh2Commands.alarmConfigure(
        seed: r.sublist(1, 5),
        tapCode: tapCode,
        armed: armed,
        vigilant: vigilant,
      ),
      step: 'alarmConfigure',
    );
  }

  /// Reads how often the alarm went off; the device then starts counting again from zero.
  Future<AlarmReport> getAlarmReport() async {
    final r = await send(Sh2Commands.alarmReport(), step: 'alarmReport');
    return AlarmReport.parse(r) ?? (throw Sh2ProtocolException('alarmReport: reply too short'));
  }

  /// The serial number as text; empty when the device has none.
  Future<String> getSerial() async {
    final r = await send(Sh2Commands.getSerial(), step: 'getSerial');
    return String.fromCharCodes(r.skip(1).takeWhile((b) => b >= 0x20 && b < 0x7f));
  }
}
