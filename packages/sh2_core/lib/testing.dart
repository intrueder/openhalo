import 'dart:async';
import 'dart:typed_data';

import 'package:sh2_core/sh2_core.dart';

/// A simulated SmartHalo 2 for tests: the device side of the handshake, authentication and password
/// reset, including the firmware's habit of keeping the old password in RAM until a reboot.
class MockDevice implements Sh2Transport {
  MockDevice({String password = ''})
    : ramPassword = password.codeUnits,
      flashPassword = password.codeUnits;

  List<int> ramPassword;
  List<int> flashPassword;
  final commands = <List<int>>[];
  bool silent = false;

  /// What the simulated device reports; tests and the demo mode change these freely.
  int battery = 87;
  int temperature = -5;
  bool pluggedIn = true;
  bool lightOn = true;
  int alarmTriggers = 0;
  bool alarmArmed = false;
  bool alarmVigilant = false;
  String serial = 'SH2DEMO0001';

  var _controller = StreamController<Sh2Notification>();
  final _pair = Sh2Crypto.generateKeyPair();
  Uint8List _seed = Sh2Crypto.randomBytes(4);
  final _slots = List<Uint8List?>.filled(4, null);
  LinkKeys? _keys;
  bool _authenticated = false;

  @override
  Stream<Sh2Notification> get notifications => _controller.stream;

  /// Power cycle: drops the link, forgets the session and reloads the password from flash.
  /// With [keepPower], only the link drops, as on a disconnect: the RAM password stays.
  Future<void> reboot({bool keepPower = false}) async {
    // Not awaited: close() only completes once a listener saw the end, and there may be none.
    unawaited(_controller.close());
    _controller = StreamController<Sh2Notification>();
    if (!keepPower) ramPassword = flashPassword;
    _keys = null;
    _authenticated = false;
    _seed = Sh2Crypto.randomBytes(4);
  }

  /// Sends an unsolicited message on the up channel.
  void push(List<int> message) => _emit(message, Sh2Frame.upPayload, Sh2Frame.upControl);

  @override
  Future<void> write(String characteristic, Uint8List value) async {
    final slot = Sh2Frame.downPayload.indexOf(characteristic);
    if (slot >= 0) {
      _slots[slot] = value;
    } else if (characteristic == Sh2Frame.downControl) {
      final request = Sh2Frame.decode(value, _slots, _keys);
      _slots.fillRange(0, 4, null);
      commands.add(request);
      if (!silent) _emit(_process(request), Sh2Frame.downPayload, Sh2Frame.downControl);
    } else {
      throw StateError('unexpected characteristic $characteristic');
    }
  }

  void _emit(List<int> message, List<String> payload, String control) {
    final frame = Sh2Frame.encode(Uint8List.fromList(message), _keys);
    for (var i = 0; i < frame.chunks.length; i++) {
      _controller.add(Sh2Notification(payload[i], frame.chunks[i]));
    }
    _controller.add(Sh2Notification(control, frame.control));
  }

  List<int> _process(Uint8List r) {
    final args = r.sublist(2);
    switch ((r[0], r[1])) {
      case (0, 0):
        return [ReturnCode.ok, 2, 2, 5, 0, 1, 0, 0, 3];
      case (0, 1):
        return [ReturnCode.ok, ..._pair.publicXY, ..._seed];
      case (0, 2):
        _keys = Sh2Crypto.deriveKeys(_pair, args, _seed);
        return [ReturnCode.ok];
      case (0, 3):
        final ok = _equal(args, ramPassword);
        if (ok) _authenticated = true;
        return [ok ? ReturnCode.ok : ReturnCode.fail];
      case (0, 4):
        if (!_authenticated) return [ReturnCode.denied];
        ramPassword = flashPassword = args;
        return [ReturnCode.ok];
      case (0, 5):
        if (!_authenticated) return [ReturnCode.denied];
        return [ReturnCode.ok, ...serial.codeUnits];
      case (0, 6):
        _seed = Sh2Crypto.randomBytes(4);
        return [ReturnCode.ok, ..._seed];
      case (0, 7):
        if (!_equal(args, Sh2Crypto.resetChallenge(_seed))) return [ReturnCode.fail];
        flashPassword = const []; // RAM keeps the old one until the next boot
        return [ReturnCode.ok];
    }
    if (r[0] >= 1 && r[0] <= 4) {
      if (!_authenticated) return [ReturnCode.denied];
      switch ((r[0], r[1])) {
        case (1, 4) when args.isNotEmpty:
          lightOn = args[0] != 0;
        case (3, 0):
          final count = alarmTriggers;
          alarmTriggers = 0;
          return [ReturnCode.ok, alarmArmed ? 1 : 0, count, alarmVigilant ? 1 : 0, 0];
        case (3, 1):
          return [ReturnCode.ok, 9, 8, 7, 6];
        case (3, 3) when args.length >= 8:
          alarmArmed = args[6] != 0;
          alarmVigilant = args[7] != 0;
        case (4, 1):
          return [
            ReturnCode.ok,
            battery,
            pluggedIn ? 1 : 0,
            0,
            0,
            1,
            lightOn ? 1 : 0,
            temperature & 0xff,
            pluggedIn ? 1 : 0,
            0,
          ];
      }
      return [ReturnCode.ok];
    }
    return [ReturnCode.unimplemented];
  }

  static bool _equal(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
