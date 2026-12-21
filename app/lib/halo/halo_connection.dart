import 'dart:async';

import 'package:sh2_core/sh2_core.dart';
import 'package:sh2_core/simulator.dart';

import '../core/generation.dart';
import 'data/halo_link.dart';
import 'data/halo_store.dart';
import 'demo_halo.dart';
import 'halo_auth.dart';
import 'halo_command.dart';
import 'halo_device.dart';
import 'halo_log.dart';

enum HaloPhase {
  /// No device is paired with this app.
  unpaired,

  /// A device is paired but not connected.
  disconnected,
  connecting,

  /// The device holds a password this app does not know (set by the official app).
  locked,

  /// The password reset was sent; it takes effect when the device reboots.
  awaitingReboot,
  ready,
}

/// The connection to the paired device: pairing, recovery of a locked device, the automatic
/// attempts, and the paired device as stored. Once the device accepts the password, the session
/// goes to [device].
class HaloConnection {
  HaloConnection({
    required this.store,
    required this.connector,
    required this.device,
    required this.log,
    required this.onChanged,
    required this.autoReconnect,
    required this.retryDelays,
    required this.rebootPoll,
    required this.launchQuietAttempts,
  });

  final HaloStore store;
  final HaloConnector connector;
  final HaloDevice device;
  final HaloLog log;

  /// Called whenever something the screens show changed.
  final void Function() onChanged;

  /// Whether the app connects again by itself: at launch, after the link drops, and while it
  /// waits for a device to restart during recovery.
  final bool autoReconnect;

  /// Waits before the automatic attempts; the last one repeats.
  final List<Duration> retryDelays;

  /// How often the app looks for the device while it waits for its restart.
  final Duration rebootPoll;

  /// Automatic attempts at launch that may fail while the screen still says "connecting".
  final int launchQuietAttempts;

  HaloPhase get phase => _phase;
  HaloPhase _phase = HaloPhase.unpaired;

  SavedHalo? get saved => _saved;
  SavedHalo? _saved;

  /// Last failure, in words for the user.
  String? get error => _error;
  String? _error;

  /// Set when the device answered a command with a refusal: that command.
  HaloCommand? get refused => _refused;
  HaloCommand? _refused;

  /// How far the current connection attempt is: 1/3 once the link is up, 2/3 after the key
  /// exchange, 1 once the device accepted the password.
  double get connectProgress => _connectProgress;
  double _connectProgress = 0;

  /// An automatic attempt is running or scheduled.
  bool get retrying => _retryTimer != null || (_busy && _automatic);

  /// The device was paired, or came back from recovery, a moment ago.
  bool get justPaired => _justPaired;
  bool _justPaired = false;

  /// The pairing that just happened finished a recovery.
  bool get justRecovered => _justRecovered;
  bool _justRecovered = false;

  /// The simulated device of the demo mode; null outside it.
  MockDevice? get demoDevice => _demo?.device;
  DemoHalo? _demo;

  HaloStore get _store => _demo?.store ?? store;

  HaloLink? _link;
  Sh2Session? _session;
  Timer? _retryTimer;
  int _attempt = 0;
  int _quietAttempts = 0;
  bool _busy = false;
  bool _automatic = false;
  bool _wanted = false;
  bool _disposed = false;

  /// Advances when the user gives up an attempt, so that a late result of it is ignored.
  final _attempts = Generation();

  /// Device the user picked while it is still locked or being paired.
  ({String id, String name})? _candidate;

  Future<void> load() async {
    try {
      _saved = await store.load();
    } on Object {
      // Secure storage can fail to decrypt, for example after a restore onto another phone.
      // Start unpaired rather than stuck; the password can still be typed in when pairing.
      _saved = null;
    }
    final reconnecting = autoReconnect && _saved != null && !_saved!.awaitingReboot;
    _phase = switch (_saved) {
      null => HaloPhase.unpaired,
      SavedHalo(awaitingReboot: true) => HaloPhase.awaitingReboot,
      // At launch the first attempts often fail while Bluetooth wakes up: show them as
      // connecting, and "out of range" only once those have failed.
      _ => reconnecting ? HaloPhase.connecting : HaloPhase.disconnected,
    };
    _quietAttempts = reconnecting ? launchQuietAttempts : 0;
    _wanted = _saved != null;
    onChanged();
    if (autoReconnect && _wanted) unawaited(_attemptAutomatically());
  }

  /// Connects to the paired device, or pairs with [id] when given. [password] is one the user
  /// typed in, tried before the empty password of an un-paired device.
  Future<void> connect({String? id, String? name, String? password}) async {
    if (_busy) return;
    if (id != null) _candidate = (id: id, name: name ?? 'SmartHalo');
    _wanted = true;
    _cancelRetry();
    await _connect(automatic: false, typed: password);
  }

  Future<void> _attemptAutomatically() async {
    _retryTimer = null;
    if (_busy || !_wanted || _disposed) return;
    await _connect(automatic: true);
  }

  Future<void> _connect({required bool automatic, String? typed}) async {
    final target = _candidate?.id ?? _saved?.id;
    if (target == null) return;
    final previous = _phase;
    final attempt = _attempts.token;
    void checkpoint() {
      if (!_attempts.isCurrent(attempt)) throw const _Abandoned();
    }

    _busy = true;
    _automatic = automatic;
    _connectProgress = 0;
    // An automatic attempt keeps the screen the user is on: "out of range" or "restart it".
    if (!automatic) {
      _setPhase(HaloPhase.connecting, clearError: true);
    } else {
      onChanged();
    }
    try {
      final session = await _open(target, attempt: attempt);
      _progress(1 / 3);
      await session.establishLink();
      checkpoint();
      _progress(2 / 3);
      final saved = _saved?.id == target ? _saved : null;
      final outcome = await authenticateHalo(
        session,
        id: target,
        name: _candidate?.name ?? 'SmartHalo',
        saved: saved,
        typed: typed,
        checkpoint: checkpoint,
      );
      switch (outcome) {
        case SavedPasswordAccepted(:final halo, :final recovered):
          await _finishPairing(halo, recovered: recovered);
        case TypedPasswordAccepted(:final halo):
          await _finishPairing(halo, paired: true);
        case DeviceUnpaired(:final halo, :final recovered):
          await keep(halo);
          await session.setPassword(halo.password.codeUnits);
          checkpoint();
          await _finishPairing(halo, paired: true, recovered: recovered);
        case DeviceLocked():
          await _drop();
          if (typed != null && typed.isNotEmpty) {
            _error = 'The device did not accept that password.';
          }
          _setPhase(saved?.awaitingReboot ?? false ? HaloPhase.awaitingReboot : HaloPhase.locked);
      }
    } on Object catch (e) {
      // Given up while it hung. Whoever gave up has closed the link and set the phase.
      if (!_attempts.isCurrent(attempt)) return;
      await _drop();
      log.note(LogKind.app, 'connect failed: ${e is HaloLinkException ? e.detail : e}');
      // A device out of range is the expected result of an automatic attempt: the screen says
      // so, without a banner. Only an attempt the user asked for explains what went wrong.
      if (!automatic) _error = describe(e);
      final quiet = automatic && previous == HaloPhase.connecting && _quietAttempts > 0;
      if (quiet) _quietAttempts--;
      _setPhase(_phaseAfterFailure(previous, quiet: quiet));
    } finally {
      if (_attempts.isCurrent(attempt)) {
        _busy = false;
        _automatic = false;
      }
    }
    _scheduleRetry();
  }

  /// Where a failed attempt leaves the screen. [quiet] keeps "connecting" through the first
  /// automatic attempts at launch.
  static HaloPhase _phaseAfterFailure(HaloPhase previous, {required bool quiet}) {
    if (quiet) return HaloPhase.connecting;
    return switch (previous) {
      HaloPhase.ready || HaloPhase.connecting => HaloPhase.disconnected,
      _ => previous,
    };
  }

  /// Gives up the attempt in flight, which may hang for as long as Android keeps trying.
  void _abandon() {
    _attempts.advance();
    _busy = false;
    _automatic = false;
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  void _scheduleRetry() {
    _cancelRetry();
    if (!autoReconnect || !_wanted || _disposed) return;
    final delay = switch (_phase) {
      HaloPhase.awaitingReboot => rebootPoll,
      HaloPhase.disconnected || HaloPhase.connecting =>
        retryDelays[_attempt < retryDelays.length ? _attempt : retryDelays.length - 1],
      _ => null,
    };
    if (delay == null) return;
    _attempt++;
    _retryTimer = Timer(delay, _attemptAutomatically);
    onChanged();
  }

  /// Erases the password of the locked device, so that it can be paired after its next reboot.
  Future<void> resetLockedDevice() async {
    final target = _candidate ?? (_saved == null ? null : (id: _saved!.id, name: _saved!.name));
    if (target == null || _busy) return;
    final previous = _phase;
    // Leaving the screen with cancelPairing gives the reset up: nothing of it may land after.
    final attempt = _attempts.token;
    _busy = true;
    _setPhase(HaloPhase.connecting, clearError: true);
    try {
      final session = await _open(target.id, attempt: attempt);
      await session.resetPassword();
      if (!_attempts.isCurrent(attempt)) return;
      await keep(
        SavedHalo(
          id: target.id,
          name: target.name,
          password: _saved?.id == target.id ? _saved!.password : Sh2Crypto.generatePassword(),
          awaitingReboot: true,
        ),
      );
      _wanted = true;
      await _drop();
      _setPhase(HaloPhase.awaitingReboot);
    } on Object catch (e) {
      // Given up while it ran: whoever gave up has closed the link and set the phase.
      if (!_attempts.isCurrent(attempt)) return;
      await _drop();
      _error = e is Sh2CommandException && e.step == 'resetPassword'
          ? 'The device refused the reset. Its firmware may differ from the published one.'
          : describe(e);
      _setPhase(previous);
    } finally {
      if (_attempts.isCurrent(attempt)) _busy = false;
    }
    if (!_attempts.isCurrent(attempt)) return;
    _scheduleRetry();
  }

  /// Leaves the locked or restart screen without pairing.
  Future<void> cancelPairing() async {
    _abandon();
    _wanted = false;
    _cancelRetry();
    await _drop();
    _candidate = null;
    if (_saved?.awaitingReboot ?? false) {
      await _store.clear();
      _saved = null;
    }
    _setPhase(_saved == null ? HaloPhase.unpaired : HaloPhase.disconnected, clearError: true);
  }

  Future<void> disconnect() async {
    _abandon();
    _wanted = false;
    _cancelRetry();
    await _drop();
    if (_phase == HaloPhase.ready || _phase == HaloPhase.connecting) {
      _setPhase(HaloPhase.disconnected);
    }
  }

  /// Forgets the device. With [unpair], also clears its password so another app can pair it.
  Future<void> forget({bool unpair = false}) async {
    if (unpair && _phase == HaloPhase.ready) await device.unpair();
    _abandon();
    _wanted = false;
    _cancelRetry();
    await _drop();
    await _store.clear();
    _saved = null;
    _candidate = null;
    device.clearReadings();
    _setPhase(HaloPhase.unpaired, clearError: true);
  }

  /// Starts the demo mode: a simulated device, nothing stored.
  Future<void> startDemo() async {
    if (_demo != null) return;
    await _drop();
    _cancelRetry();
    _demo = DemoHalo();
    _saved = null;
    _phase = HaloPhase.unpaired;
    await connect(id: 'demo', name: 'Demo Halo');
    _justPaired = false;
    onChanged();
  }

  Future<void> exitDemo() async {
    if (_demo == null) return;
    await _drop();
    _demo = null;
    device.clearReadings();
    _error = null;
    _candidate = null;
    await load();
  }

  void acknowledgePaired() {
    _justPaired = false;
    _justRecovered = false;
    onChanged();
  }

  void clearError() {
    _error = null;
    _refused = null;
    onChanged();
  }

  /// Stores [halo] as the paired device, then keeps it.
  Future<void> keep(SavedHalo halo) async {
    await _store.save(halo);
    _saved = halo;
  }

  /// Takes the result of a command of [device]: a failure goes to [error], a refusal to
  /// [refused] too; a success clears both.
  void report(HaloCommand what, Object? failure) {
    if (failure == null) {
      if (_error == null && _refused == null) return;
      _error = null;
      _refused = null;
    } else {
      _error = describe(failure);
      _refused = failure is Sh2CommandException ? what : null;
      log.note(LogKind.app, '${what.label} failed: $_error');
    }
    onChanged();
  }

  /// The device went away while connected: close what is left and try again later.
  Future<void> linkLost() async {
    _error = 'The SmartHalo disconnected';
    try {
      await _drop();
    } on Object catch (e) {
      // The link is gone either way; the phase must still move on.
      log.note(LogKind.app, 'closing the link failed: $e');
    }
    if (_disposed) return;
    _setPhase(HaloPhase.disconnected);
    _attempt = 0;
    _scheduleRetry();
  }

  Future<Sh2Session> _open(String id, {required int attempt}) async {
    await _drop();
    final link = _demo?.link() ?? await connector(id);
    if (!_attempts.isCurrent(attempt)) {
      // The connection arrived after the user gave up on it.
      unawaited(link.disconnect());
      throw const _Abandoned();
    }
    _link = link;
    return _session = Sh2Session(link.transport, onTraffic: log.traffic);
  }

  Future<void> _finishPairing(SavedHalo halo, {bool paired = false, bool recovered = false}) async {
    await keep(halo);
    _candidate = null;
    _attempt = 0;
    _quietAttempts = 0;
    _justPaired = paired || recovered;
    _justRecovered = recovered;
    _connectProgress = 1;
    device.attach(_session!);
    _setPhase(HaloPhase.ready, clearError: true);
    await device.setUp(halo);
  }

  Future<void> _drop() async {
    final link = _link;
    final session = _session;
    _link = null;
    _session = null;
    await device.detach();
    await session?.close();
    await link?.disconnect();
  }

  void _progress(double value) {
    _connectProgress = value;
    onChanged();
  }

  void _setPhase(HaloPhase phase, {bool clearError = false}) {
    if (_phase != phase) log.note(LogKind.app, phase.name);
    _phase = phase;
    if (clearError) {
      _error = null;
      _refused = null;
    }
    onChanged();
  }

  /// A failure in words for the user.
  static String describe(Object e) => switch (e) {
    Sh2Exception() => e.message,
    TimeoutException() => 'The SmartHalo did not answer. Is it nearby and awake?',
    _ => e.toString(),
  };

  void dispose() {
    _disposed = true;
    _cancelRetry();
    unawaited(_drop());
  }
}

class _Abandoned implements Exception {
  const _Abandoned();
}
