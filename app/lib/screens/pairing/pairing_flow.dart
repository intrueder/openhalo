import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../halo_controller.dart';
import '../../halo_scan.dart';
import '../../permissions.dart';
import '../../ui/halo.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets.dart';

part 'pairing_parts.dart';
part 'pairing_screens.dart';

/// Everything between opening the app and a connected halo: first launch, permissions, the
/// search, pairing, the recovery of a device locked by the old app, and a paired device that is
/// out of range. It follows the [HaloController] and the scanner and shows the step they are at.
class PairingFlow extends StatefulWidget {
  const PairingFlow({super.key});

  /// The clock behind "Restart noticed at"; a test fixes it so that screenshots do not change.
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  @override
  State<PairingFlow> createState() => _PairingFlowState();
}

class _PairingFlowState extends State<PairingFlow> with WidgetsBindingObserver {
  static const _walkthrough = [
    AppPermission.bluetooth,
    AppPermission.location,
    AppPermission.notifications,
  ];

  /// How long "nothing nearby" waits before it searches again by itself.
  static const _quietPause = Duration(seconds: 12);

  /// How long "There it is." stays before the celebration.
  static const _noticePause = Duration(seconds: 3);

  AppScope? _scope;
  HaloController get _halo => _scope!.halo;
  HaloScanner get _scanner => _scope!.scanner;
  PermissionGate get _permissions => _scope!.permissions;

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.of(context);
    final previous = _scope;
    if (identical(previous?.halo, scope.halo) && identical(previous?.scanner, scope.scanner)) {
      _scope = scope;
      return;
    }
    previous?.halo.removeListener(_changed);
    previous?.scanner.removeListener(_changed);
    _scope = scope;
    scope.halo.addListener(_changed);
    scope.scanner.addListener(_changed);
    if (previous == null && scope.settings.onboarded) {
      // Someone who has been here before goes straight to the search.
      _welcomed = true;
      _steps = const [];
      unawaited(_checkBluetooth());
    }
    // After this build: a scan started here would notify while the tree is being built.
    scheduleMicrotask(_changed);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the system settings, where the permission may have been granted.
    if (state == AppLifecycleState.resumed && _bluetoothGranted == false) {
      unawaited(_checkBluetooth());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scope?.halo.removeListener(_changed);
    _scope?.scanner.removeListener(_changed);
    _quietTimer?.cancel();
    _noticeTimer?.cancel();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _changed());
      return;
    }
    _sync();
    setState(() {});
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
        _noticedAt = PairingFlow.now();
        _noticeTimer = Timer(_noticePause, _leaveNotice);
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
      _quietTimer ??= Timer(_quietPause, _searchQuietly);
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
    if (!mounted || !_searchStage || _scanner.scanning) return;
    _help = true;
    unawaited(_scanner.scan());
  }

  void _leaveNotice() {
    _noticeTimer?.cancel();
    _noticeTimer = null;
    if (!mounted) return;
    setState(() => _noticeSeen = true);
    _changed();
  }

  Future<void> _checkBluetooth() async {
    final granted = await _permissions.has(AppPermission.bluetooth);
    if (!mounted) return;
    _bluetoothGranted = granted;
    if (granted) _bluetoothRefused = false;
    _changed();
  }

  Future<void> _leaveWelcome() async {
    final scope = _scope!;
    final pending = <AppPermission>[];
    for (final permission in _walkthrough) {
      if (!await scope.permissions.has(permission)) pending.add(permission);
    }
    unawaited(scope.settings.setOnboarded(true));
    if (!mounted) return;
    _welcomed = true;
    _steps = pending;
    _step = 0;
    _changed();
    if (pending.isEmpty) await _checkBluetooth();
  }

  Future<void> _answerStep({required bool allow}) async {
    final steps = _steps!;
    if (_step >= steps.length) return;
    final index = _step;
    if (allow) await _permissions.request(steps[index]);
    // A second tap while Android's dialog was open must not skip a step.
    if (!mounted || _step != index) return;
    _step = index + 1;
    _changed();
    if (_step >= steps.length) await _checkBluetooth();
  }

  Future<void> _allowBluetooth() async {
    if (_bluetoothRefused) {
      await _permissions.openSettings();
      return;
    }
    final granted = await _permissions.request(AppPermission.bluetooth);
    if (!mounted) return;
    _bluetoothGranted = granted;
    _bluetoothRefused = !granted;
    _changed();
  }

  void _searchAgain() {
    _help = false;
    _dismissedProblem = null;
    _scanRequested = true;
    unawaited(_scanner.scan());
    _changed();
  }

  Future<void> _pick(FoundHalo found) async {
    _pickedName = _Found.label(found);
    await _scanner.stop();
    await _halo.connect(id: found.id, name: found.name);
  }

  Future<void> _startDemo() async {
    setState(() => _demoStarting = true);
    await _scanner.stop();
    await _halo.startDemo();
    if (mounted) setState(() => _demoStarting = false);
  }

  Future<void> _cancelConnecting() async {
    _cancelled = true;
    await _halo.cancelPairing();
  }

  Future<void> _erase() async {
    setState(() => _erasing = true);
    await _halo.resetLockedDevice();
  }

  Future<void> _finishByHand() async {
    setState(() => _notYet = false);
    await _halo.connect();
    if (!mounted) return;
    // No failure and still waiting: the device answered with its old password.
    setState(() => _notYet = _halo.phase == HaloPhase.awaitingReboot && _halo.error == null);
  }

  Future<void> _confirm({
    required String title,
    required String text,
    required String confirm,
    required String cancel,
    required Future<void> Function() then,
  }) async {
    final yes = await showOhSheet<bool>(
      context,
      builder: (context) =>
          _ConfirmSheet(title: title, text: text, confirm: confirm, cancel: cancel),
    );
    if (yes == true) await then();
  }

  void _stopRecovery() {
    unawaited(
      _confirm(
        title: 'Stop the recovery?',
        text:
            'The old pairing is already erased on the device, and that takes effect at its next restart. '
            'After that you can pair it like a new one, from the search.',
        confirm: 'Stop the recovery',
        cancel: 'Keep going',
        then: _halo.cancelPairing,
      ),
    );
  }

  void _forget() {
    final name = _halo.saved?.name ?? 'this halo';
    unawaited(
      _confirm(
        title: 'Forget $name?',
        text:
            'This phone drops the pairing and the password it keeps for the device. The device keeps that '
            'password, so pairing it again means going through the recovery.',
        confirm: 'Forget this halo',
        cancel: 'Keep it',
        then: _halo.forget,
      ),
    );
  }

  String _clock(DateTime time) {
    String two(int n) => n.toString().padLeft(2, '0');
    if (_scope!.settings.is24h) return '${two(time.hour)}:${two(time.minute)}';
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    return '$hour:${two(time.minute)} ${time.hour < 12 ? 'am' : 'pm'}';
  }

  /// The failure to show, if any: the controller's, or the reason a search could not start.
  Widget? _alert() {
    final error = _halo.error;
    if (error != null) return _Alert(error, onDismiss: _halo.clearError);
    final problem = _scanner.problem;
    if (_searchStage && problem != null && problem != _dismissedProblem) {
      return _Alert(problem, onDismiss: () => setState(() => _dismissedProblem = problem));
    }
    return null;
  }

  /// The step to show, with a name that changes exactly when the screen does.
  (String, Widget) _screen() {
    final halo = _halo;
    final alert = _alert();
    final name = halo.saved?.name ?? _pickedName ?? 'your halo';
    if (_demoStarting) {
      return (
        'connecting',
        _Connecting(
          title: 'Starting the demo',
          text: 'A simulated halo to look around with.',
          progress: halo.connectProgress,
        ),
      );
    }
    switch (halo.phase) {
      case HaloPhase.unpaired:
        return _unpaired(alert);
      case HaloPhase.connecting:
        return (
          'connecting',
          _erasing
              ? _Connecting(
                  title: 'Erasing the old pairing',
                  text: 'Keep the phone close to $name.',
                  progress: halo.connectProgress,
                )
              : _Connecting(
                  title: 'Saying hello',
                  text: 'Connecting to $name. Keep the phone close.',
                  progress: halo.connectProgress,
                  // Stopping is only harmless while nothing is stored about this device.
                  onCancel: halo.saved == null ? _cancelConnecting : null,
                ),
        );
      case HaloPhase.locked:
        if (_typing) {
          return (
            'password',
            _PasswordEnter(
              alert: alert,
              onSubmit: (password) => halo.connect(password: password),
              onBack: () => setState(() => _typing = false),
            ),
          );
        }
        return (
          'recover1',
          _Recover1(
            alert: alert,
            onErase: _erase,
            onPassword: () => setState(() => _typing = true),
            onLeave: halo.cancelPairing,
          ),
        );
      case HaloPhase.awaitingReboot:
        if (_stuck) {
          return (
            'recover3',
            _Recover3(
              alert: alert,
              name: name,
              notYet: _notYet,
              onFinish: _finishByHand,
              onBack: () => setState(() => _stuck = false),
              onLeave: _stopRecovery,
            ),
          );
        }
        return (
          'recover2',
          _Recover2(
            alert: alert,
            watching: halo.autoReconnect || halo.retrying,
            onStuck: () => setState(() => _stuck = true),
          ),
        );
      case HaloPhase.ready:
        if (!halo.justPaired) return ('done', const OhPage(child: SizedBox.expand()));
        if (halo.justRecovered && !_noticeSeen) {
          return (
            'noticed',
            _RecoverNoticed(
              alert: alert,
              time: _clock(_noticedAt ?? PairingFlow.now()),
              onContinue: _leaveNotice,
            ),
          );
        }
        return ('paired', _Paired(alert: alert, onDone: halo.acknowledgePaired));
      case HaloPhase.disconnected:
        return (
          'outOfRange',
          _OutOfRange(
            alert: alert,
            name: name,
            battery: halo.state?.batteryPercent,
            retrying: halo.retrying,
            automatic: halo.autoReconnect,
            alarmArmed: halo.saved?.alarmArmed ?? false,
            onRetry: halo.connect,
            onForget: _forget,
          ),
        );
    }
  }

  (String, Widget) _unpaired(Widget? alert) {
    final scanner = _scanner;
    final steps = _steps;
    if (!_welcomed || steps == null) {
      return ('welcome', _Welcome(alert: alert, onFind: _leaveWelcome, onDemo: _startDemo));
    }
    if (_step < steps.length) {
      return (
        'permission$_step',
        _PermissionStep(
          alert: alert,
          permission: steps[_step],
          caption: 'Setting up · ${_step + 1} of ${steps.length}',
          progress: (_step + 1) / steps.length,
          onAllow: () => _answerStep(allow: true),
          skipLabel: 'Not now',
          onSkip: () => _answerStep(allow: false),
        ),
      );
    }
    if (_bluetoothGranted == false || scanner.bluetooth == BluetoothAvailability.denied) {
      // Skipped or refused earlier, and there is no searching without it.
      return (
        'bluetoothPermission',
        _PermissionStep(
          alert: alert,
          permission: AppPermission.bluetooth,
          caption: 'Before searching',
          progress: 1 / 3,
          allowLabel: _bluetoothRefused ? 'Open Android settings' : null,
          extraNote: _bluetoothRefused
              ? 'Android did not ask. Allow "Nearby devices" for OpenHalo in its settings, then come back.'
              : null,
          onAllow: _allowBluetooth,
          skipLabel: 'Look around in demo mode',
          onSkip: _startDemo,
        ),
      );
    }
    final bluetooth = scanner.bluetooth;
    if (bluetooth == BluetoothAvailability.off || bluetooth == BluetoothAvailability.unsupported) {
      return (
        'bluetoothOff',
        _BluetoothOff(
          alert: alert,
          unsupported: bluetooth == BluetoothAvailability.unsupported,
          onTurnOn: scanner.turnOn,
          onDemo: _startDemo,
        ),
      );
    }
    if (scanner.found.isNotEmpty) {
      return (
        'found',
        _Found(
          alert: alert,
          found: scanner.found,
          searching: scanner.scanning,
          onPick: _pick,
          onRetry: _searchAgain,
        ),
      );
    }
    final looking = !_scanRequested || (scanner.scanning && !_help);
    if (looking) {
      return ('searching', _Searching(alert: alert, onHelp: () => setState(() => _help = true)));
    }
    return (
      'notFound',
      _NotFound(alert: alert, searching: scanner.scanning, onRetry: _searchAgain),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (name, screen) = _screen();
    final still = MediaQuery.disableAnimationsOf(context);
    final back = _backStep();
    return PopScope(
      canPop: back == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back?.call();
      },
      child: AnimatedSwitcher(
        duration: Duration(milliseconds: still ? 120 : 200),
        child: KeyedSubtree(key: ValueKey(name), child: screen),
      ),
    );
  }

  /// What the system Back does here, or null where it should leave the app. The flow is one
  /// route, so without this Back would close the app from every step.
  VoidCallback? _backStep() => switch (_halo.phase) {
    HaloPhase.unpaired when _welcomed => _backToWelcome,
    HaloPhase.connecting when !_erasing => _cancelConnecting,
    HaloPhase.locked when _typing => () => setState(() => _typing = false),
    HaloPhase.awaitingReboot when _stuck => () => setState(() => _stuck = false),
    _ => null,
  };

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
