import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../../../core/permissions.dart';
import '../../../../core/settings.dart';
import '../../../../halo/data/halo_scan.dart';
import '../../../../halo/halo_connection.dart' show HaloPhase;
import '../../../../halo/halo_controller.dart';
import 'pairing_step.dart';

/// The state of the pairing flow: everything between opening the app and a connected halo. It
/// follows the [HaloController] and the scanner, says in [step] which screen applies, and takes
/// the user's answers through its intent methods.
class PairingViewModel extends ChangeNotifier {
  PairingViewModel({
    required HaloController halo,
    required HaloScanner scanner,
    required this._permissions,
    required AppSettings settings,
    this._clock = DateTime.now,
    this.quietPause = const Duration(seconds: 12),
    this.noticePause = const Duration(seconds: 3),
  }) : _halo = halo,
       _scanner = scanner,
       _settings = settings {
    halo.addListener(_changed);
    scanner.addListener(_changed);
    if (settings.onboarded) {
      // Someone who has been here before goes straight to the search.
      _welcomed = true;
      _steps = const [];
      unawaited(_checkBluetooth());
    }
    // After the current build: a scan started here would notify while the tree is being built.
    scheduleMicrotask(_changed);
  }

  static const _walkthrough = [
    AppPermission.bluetooth,
    AppPermission.location,
    AppPermission.notifications,
  ];

  final HaloController _halo;
  final HaloScanner _scanner;
  final PermissionGate _permissions;
  final AppSettings _settings;

  /// The clock behind "Restart noticed at".
  final DateTime Function() _clock;

  /// How long "nothing nearby" waits before it searches again by itself.
  final Duration quietPause;

  /// How long "There it is." stays before the celebration.
  final Duration noticePause;

  bool _disposed = false;
  bool _welcomed = false;

  /// The permissions still to ask for; null until Welcome is left.
  List<AppPermission>? _steps;
  int _step = 0;

  /// Whether the app may use Bluetooth; null until it has asked the system.
  bool? _bluetoothGranted;

  /// Android no longer shows its dialog: only the system settings can grant it.
  bool _bluetoothRefused = false;
  bool _scanRequested = false;

  /// The user asked why nothing shows up; the explanation stays while the search goes on.
  bool _help = false;
  Timer? _quietTimer;
  String? _dismissedProblem;

  String? _pickedName;
  bool _erasing = false;
  bool _cancelled = false;
  bool _demoStarting = false;
  bool _typing = false;
  bool _stuck = false;
  bool _notYet = false;

  bool _noticeSeen = false;
  DateTime? _noticedAt;
  Timer? _noticeTimer;
  bool _celebrated = false;
  HaloPhase? _lastPhase;

  bool get _searchStage =>
      _halo.phase == HaloPhase.unpaired && _welcomed && _steps != null && _step >= _steps!.length;

  /// The name of the paired device, if one is saved.
  String? get savedName => _halo.saved?.name;

  /// The failure to show, if any: the controller's, or the reason a search could not start.
  String? get alert {
    final error = _halo.error;
    if (error != null) return error;
    final problem = _scanner.problem;
    if (_searchStage && problem != null && problem != _dismissedProblem) return problem;
    return null;
  }

  /// The step to show.
  PairingStep get step {
    final halo = _halo;
    final name = halo.saved?.name ?? _pickedName ?? 'your halo';
    if (_demoStarting) {
      return PairingConnecting(
        task: PairingTask.demo,
        name: name,
        progress: halo.connectProgress,
        canCancel: false,
      );
    }
    return switch (halo.phase) {
      HaloPhase.unpaired => _unpairedStep(),
      HaloPhase.connecting => PairingConnecting(
        task: _erasing ? PairingTask.erasing : PairingTask.pairing,
        name: name,
        progress: halo.connectProgress,
        canCancel: !_erasing && halo.saved == null,
      ),
      HaloPhase.locked => _typing ? const PairingPassword() : const PairingLocked(),
      HaloPhase.awaitingReboot =>
        _stuck
            ? PairingFinishByHand(name: name, notYet: _notYet)
            : PairingAwaitingRestart(watching: halo.autoReconnect || halo.retrying),
      HaloPhase.ready when !halo.justPaired => const PairingDone(),
      HaloPhase.ready when halo.justRecovered && !_noticeSeen => PairingRestartNoticed(
        at: _noticedAt ?? _clock(),
      ),
      HaloPhase.ready => const PairingPaired(),
      HaloPhase.disconnected => PairingOutOfRange(
        name: name,
        battery: halo.state?.batteryPercent,
        retrying: halo.retrying,
        automatic: halo.autoReconnect,
        alarmArmed: halo.saved?.alarmArmed ?? false,
      ),
    };
  }

  PairingStep _unpairedStep() {
    final scanner = _scanner;
    final steps = _steps;
    if (!_welcomed || steps == null) return const PairingWelcome();
    if (_step < steps.length) {
      return PairingPermission(permission: steps[_step], index: _step, count: steps.length);
    }
    if (_bluetoothGranted == false || scanner.bluetooth == BluetoothAvailability.denied) {
      // Skipped or refused earlier, and there is no searching without it.
      return PairingBluetoothPermission(refused: _bluetoothRefused);
    }
    final bluetooth = scanner.bluetooth;
    if (bluetooth == BluetoothAvailability.off || bluetooth == BluetoothAvailability.unsupported) {
      return PairingBluetoothOff(unsupported: bluetooth == BluetoothAvailability.unsupported);
    }
    if (scanner.found.isNotEmpty) {
      return PairingFound(devices: scanner.found, searching: scanner.scanning);
    }
    final looking = !_scanRequested || (scanner.scanning && !_help);
    if (looking) return const PairingSearching();
    return PairingNotFound(searching: scanner.scanning);
  }

  /// Whether the system Back stays in the flow; where it does not, it leaves the app. The flow
  /// is one route, so without this Back would close the app from every step.
  bool get handlesBack => _backStep() != null;

  /// What the system Back does here, when [handlesBack].
  void back() => _backStep()?.call();

  VoidCallback? _backStep() => switch (_halo.phase) {
    HaloPhase.unpaired when _welcomed => _backToWelcome,
    HaloPhase.connecting when !_erasing => () => unawaited(cancelConnecting()),
    HaloPhase.locked when _typing => closePassword,
    HaloPhase.awaitingReboot when _stuck => showRestartHelp,
    _ => null,
  };

  @override
  void dispose() {
    _disposed = true;
    _halo.removeListener(_changed);
    _scanner.removeListener(_changed);
    _quietTimer?.cancel();
    _noticeTimer?.cancel();
    super.dispose();
  }

  void _changed() {
    if (_disposed) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _changed());
      return;
    }
    _sync();
    notifyListeners();
  }

  /// Brings the flow's own state in line with the controller and the scanner: forgets what
  /// belonged to a step that is over, and starts what the current step does by itself.
  void _sync() {
    final halo = _halo;
    final phase = halo.phase;
    if (phase != _lastPhase) {
      if (phase == HaloPhase.ready && _lastPhase == HaloPhase.connecting && !_demoStarting) {
        unawaited(HapticFeedback.mediumImpact());
      }
      if (phase == HaloPhase.connecting) _cancelled = false;
      if (phase != HaloPhase.connecting) _erasing = false;
      if (phase == HaloPhase.unpaired ||
          phase == HaloPhase.ready ||
          phase == HaloPhase.disconnected) {
        _typing = false;
        _stuck = false;
        _notYet = false;
      }
      if (phase == HaloPhase.awaitingReboot) _typing = false;
      _lastPhase = phase;
    }

    // Stopping a connection half-way makes it fail; that failure is not news to the user.
    if (_cancelled && phase != HaloPhase.connecting && halo.error != null) {
      _cancelled = false;
      scheduleMicrotask(halo.clearError);
    }

    if (phase == HaloPhase.ready && halo.justPaired) {
      if (halo.justRecovered && _noticedAt == null) {
        _noticedAt = _clock();
        _noticeTimer = Timer(noticePause, continueAfterNotice);
      }
      final celebrating = !halo.justRecovered || _noticeSeen;
      if (celebrating && !_celebrated && !_demoStarting) {
        _celebrated = true;
        unawaited(HapticFeedback.heavyImpact());
      }
    } else {
      _noticeTimer?.cancel();
      _noticeTimer = null;
      _noticedAt = null;
      _noticeSeen = false;
      _celebrated = false;
    }

    final scanner = _scanner;
    if (!_searchStage || _bluetoothGranted != true) {
      _scanRequested = false;
      _help = false;
      _stopQuietSearch();
      return;
    }
    if (scanner.bluetooth != BluetoothAvailability.on) {
      // Searches again by itself once Bluetooth is back.
      _scanRequested = false;
      _stopQuietSearch();
      return;
    }
    if (!_scanRequested && !scanner.scanning) {
      _scanRequested = true;
      unawaited(scanner.scan());
    }
    if (!scanner.scanning && scanner.found.isEmpty) {
      _quietTimer ??= Timer(quietPause, _searchQuietly);
    } else {
      _stopQuietSearch();
    }
  }

  void _stopQuietSearch() {
    _quietTimer?.cancel();
    _quietTimer = null;
  }

  void _searchQuietly() {
    _quietTimer = null;
    if (_disposed || !_searchStage || _scanner.scanning) return;
    _help = true;
    unawaited(_scanner.scan());
  }

  Future<void> _checkBluetooth() async {
    final granted = await _permissions.has(AppPermission.bluetooth);
    if (_disposed) return;
    _bluetoothGranted = granted;
    if (granted) _bluetoothRefused = false;
    _changed();
  }

  /// The app is back in front, perhaps from the system settings, where the permission may have
  /// been granted.
  void appResumed() {
    if (_bluetoothGranted == false) unawaited(_checkBluetooth());
  }

  /// Leaves Welcome for the permissions this phone has not granted yet, then the search.
  Future<void> findHalo() async {
    final pending = <AppPermission>[];
    for (final permission in _walkthrough) {
      if (!await _permissions.has(permission)) pending.add(permission);
    }
    unawaited(_settings.setOnboarded(true));
    if (_disposed) return;
    _welcomed = true;
    _steps = pending;
    _step = 0;
    _changed();
    if (pending.isEmpty) await _checkBluetooth();
  }

  /// Asks the system for the permission of the current walkthrough step, then moves on.
  Future<void> allowPermission() => _answerStep(allow: true);

  /// Moves on from the current walkthrough step without asking.
  Future<void> skipPermission() => _answerStep(allow: false);

  Future<void> _answerStep({required bool allow}) async {
    final steps = _steps!;
    if (_step >= steps.length) return;
    final index = _step;
    if (allow) await _permissions.request(steps[index]);
    // A second tap while Android's dialog was open must not skip a step.
    if (_disposed || _step != index) return;
    _step = index + 1;
    _changed();
    if (_step >= steps.length) await _checkBluetooth();
  }

  /// Asks for the Bluetooth permission before the search, or opens the system settings where
  /// Android no longer asks.
  Future<void> allowBluetooth() async {
    if (_bluetoothRefused) {
      await _permissions.openSettings();
      return;
    }
    final granted = await _permissions.request(AppPermission.bluetooth);
    if (_disposed) return;
    _bluetoothGranted = granted;
    _bluetoothRefused = !granted;
    _changed();
  }

  /// Asks the system to switch Bluetooth on; the search starts once it is.
  Future<void> turnOnBluetooth() => _scanner.turnOn();

  /// The user asked why nothing shows up.
  void showHelp() {
    _help = true;
    notifyListeners();
  }

  void searchAgain() {
    _help = false;
    _dismissedProblem = null;
    _scanRequested = true;
    unawaited(_scanner.scan());
    _changed();
  }

  /// Ends the search and pairs with [found].
  Future<void> pick(FoundHalo found) async {
    _pickedName = found.label;
    await _scanner.stop();
    await _halo.connect(id: found.id, name: found.name);
  }

  /// Starts the simulated halo of demo mode.
  Future<void> startDemo() async {
    _demoStarting = true;
    notifyListeners();
    await _scanner.stop();
    await _halo.startDemo();
    if (_disposed) return;
    _demoStarting = false;
    notifyListeners();
  }

  /// Stops a pairing half-way, back to the search.
  Future<void> cancelConnecting() async {
    _cancelled = true;
    await _halo.cancelPairing();
  }

  /// Erases the old pairing of a locked device, which the user confirmed is theirs.
  Future<void> erase() async {
    _erasing = true;
    notifyListeners();
    await _halo.resetLockedDevice();
  }

  /// Leaves a locked device as it is.
  Future<void> leaveLocked() => _halo.cancelPairing();

  /// Opens the step where the user types the device password.
  void enterPassword() {
    _typing = true;
    notifyListeners();
  }

  /// Back from the password to the recovery.
  void closePassword() {
    _typing = false;
    notifyListeners();
  }

  /// Pairs a locked device with [password], already without spaces.
  Future<void> submitPassword(String password) => _halo.connect(password: password);

  /// The user restarted the device and the app did not notice: finishing by hand.
  void reportStuck() {
    _stuck = true;
    notifyListeners();
  }

  /// Back from finishing by hand to how to restart the device.
  void showRestartHelp() {
    _stuck = false;
    notifyListeners();
  }

  /// Tries to finish the recovery now.
  Future<void> finishByHand() async {
    _notYet = false;
    notifyListeners();
    await _halo.connect();
    if (_disposed) return;
    // No failure and still waiting: the device answered with its old password.
    _notYet = _halo.phase == HaloPhase.awaitingReboot && _halo.error == null;
    notifyListeners();
  }

  /// Gives the recovery up; the user confirmed it.
  Future<void> stopRecovery() => _halo.cancelPairing();

  /// Leaves "There it is." for the celebration.
  void continueAfterNotice() {
    _noticeTimer?.cancel();
    _noticeTimer = null;
    if (_disposed) return;
    _noticeSeen = true;
    _changed();
  }

  /// Ends the celebration of a new pairing.
  void acknowledgePaired() => _halo.acknowledgePaired();

  /// Looks for a paired device that is out of range now.
  Future<void> retryConnection() => _halo.connect();

  /// Drops the pairing of the saved device; the user confirmed it.
  Future<void> forget() => _halo.forget();

  /// Hides the failure shown by [alert].
  void dismissAlert() {
    if (_halo.error != null) {
      _halo.clearError();
      return;
    }
    _dismissedProblem = _scanner.problem;
    notifyListeners();
  }

  /// Back to Welcome, where demo mode is offered; the search starts again from its button.
  void _backToWelcome() {
    unawaited(_scanner.stop());
    _quietTimer?.cancel();
    _welcomed = false;
    _steps = null;
    _step = 0;
    _help = false;
    _scanRequested = false;
    _changed();
  }
}
