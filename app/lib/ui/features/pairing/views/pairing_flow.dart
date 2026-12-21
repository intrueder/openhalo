import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/app_scope.dart';
import '../../../../core/permissions.dart';
import '../../../../nav/format.dart';
import '../../../core/design_system.dart';
import '../view_models/pairing_step.dart';
import '../view_models/pairing_view_model.dart';
import '../widgets/flow_parts.dart';
import 'steps/connecting_steps.dart';
import 'steps/locked_step.dart';
import 'steps/out_of_range_step.dart';
import 'steps/password_step.dart';
import 'steps/permission_steps.dart';
import 'steps/recovery_steps.dart';
import 'steps/search_steps.dart';
import 'steps/welcome_step.dart';

/// Everything between opening the app and a connected halo: first launch, permissions, the
/// search, pairing, the recovery of a device locked by the old app, and a paired device that is
/// out of range. A [PairingViewModel] follows the controller and the scanner; this widget shows
/// the step it is at.
class PairingFlow extends StatefulWidget {
  const PairingFlow({super.key});

  /// The clock behind "Restart noticed at"; a test fixes it so that screenshots do not change.
  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  @override
  State<PairingFlow> createState() => _PairingFlowState();
}

class _PairingFlowState extends State<PairingFlow> with WidgetsBindingObserver {
  AppScope? _scope;
  PairingViewModel? _model;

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
    _scope = scope;
    if (identical(previous?.halo, scope.halo) && identical(previous?.scanner, scope.scanner)) {
      return;
    }
    _model?.dispose();
    _model = PairingViewModel(
      halo: scope.halo,
      scanner: scope.scanner,
      permissions: scope.permissions,
      settings: scope.settings,
      clock: () => PairingFlow.now(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _model?.appResumed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _model?.dispose();
    super.dispose();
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
          ConfirmSheet(title: title, text: text, confirm: confirm, cancel: cancel),
    );
    if (yes == true) await then();
  }

  void _stopRecovery(PairingViewModel model) {
    unawaited(
      _confirm(
        title: 'Stop the recovery?',
        text:
            'The old pairing is already erased on the device, and that takes effect at its next restart. '
            'After that you can pair it like a new one, from the search.',
        confirm: 'Stop the recovery',
        cancel: 'Keep going',
        then: model.stopRecovery,
      ),
    );
  }

  void _forget(PairingViewModel model) {
    final name = model.savedName ?? 'this halo';
    unawaited(
      _confirm(
        title: 'Forget $name?',
        text:
            'This phone drops the pairing and the password it keeps for the device. The device keeps that '
            'password, so pairing it again means going through the recovery.',
        confirm: 'Forget this halo',
        cancel: 'Keep it',
        then: model.forget,
      ),
    );
  }

  /// The widget of [step], with [alert] as the failure it shows.
  Widget _screen(PairingViewModel model, PairingStep step, Widget? alert) => switch (step) {
    PairingWelcome() => WelcomeStep(alert: alert, onFind: model.findHalo, onDemo: model.startDemo),
    PairingPermission(:final permission, :final index, :final count) => PermissionStep(
      alert: alert,
      permission: permission,
      caption: 'Setting up · ${index + 1} of $count',
      progress: (index + 1) / count,
      onAllow: model.allowPermission,
      skipLabel: 'Not now',
      onSkip: model.skipPermission,
    ),
    PairingBluetoothPermission(:final refused) => PermissionStep(
      alert: alert,
      permission: AppPermission.bluetooth,
      caption: 'Before searching',
      progress: 1 / 3,
      allowLabel: refused ? 'Open Android settings' : null,
      extraNote: refused
          ? 'Android did not ask. Allow "Nearby devices" for OpenHalo in its settings, then come back.'
          : null,
      onAllow: model.allowBluetooth,
      skipLabel: 'Look around in demo mode',
      onSkip: model.startDemo,
    ),
    PairingBluetoothOff(:final unsupported) => BluetoothOffStep(
      alert: alert,
      unsupported: unsupported,
      onTurnOn: model.turnOnBluetooth,
      onDemo: model.startDemo,
    ),
    PairingSearching() => SearchingStep(alert: alert, onHelp: model.showHelp),
    PairingNotFound(:final searching) => NotFoundStep(
      alert: alert,
      searching: searching,
      onRetry: model.searchAgain,
    ),
    PairingFound(:final devices, :final searching) => FoundStep(
      alert: alert,
      found: devices,
      searching: searching,
      onPick: model.pick,
      onRetry: model.searchAgain,
    ),
    PairingConnecting(:final progress, task: PairingTask.demo) => ConnectingStep(
      title: 'Starting the demo',
      text: 'A simulated halo to look around with.',
      progress: progress,
    ),
    PairingConnecting(:final name, :final progress, task: PairingTask.erasing) => ConnectingStep(
      title: 'Erasing the old pairing',
      text: 'Keep the phone close to $name.',
      progress: progress,
    ),
    PairingConnecting(:final name, :final progress, :final canCancel) => ConnectingStep(
      title: 'Saying hello',
      text: 'Connecting to $name. Keep the phone close.',
      progress: progress,
      onCancel: canCancel ? model.cancelConnecting : null,
    ),
    PairingLocked() => LockedStep(
      alert: alert,
      onErase: model.erase,
      onPassword: model.enterPassword,
      onLeave: model.leaveLocked,
    ),
    PairingPassword() => PasswordStep(
      alert: alert,
      onSubmit: model.submitPassword,
      onBack: model.closePassword,
    ),
    PairingAwaitingRestart(:final watching) => RestartStep(
      alert: alert,
      watching: watching,
      onStuck: model.reportStuck,
    ),
    PairingFinishByHand(:final name, :final notYet) => FinishStep(
      alert: alert,
      name: name,
      notYet: notYet,
      onFinish: model.finishByHand,
      onBack: model.showRestartHelp,
      onLeave: () => _stopRecovery(model),
    ),
    PairingRestartNoticed(:final at) => RestartNoticedStep(
      alert: alert,
      time: formatClock(at, is24h: _scope!.settings.is24h),
      onContinue: model.continueAfterNotice,
    ),
    PairingPaired() => PairedStep(alert: alert, onDone: model.acknowledgePaired),
    PairingDone() => const OhPage(child: SizedBox.expand()),
    PairingOutOfRange() => OutOfRangeStep(
      alert: alert,
      name: step.name,
      battery: step.battery,
      retrying: step.retrying,
      automatic: step.automatic,
      alarmArmed: step.alarmArmed,
      onRetry: model.retryConnection,
      onForget: () => _forget(model),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final model = _model!;
    final still = MediaQuery.disableAnimationsOf(context);
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final step = model.step;
        final message = model.alert;
        final alert = message == null ? null : FlowAlert(message, onDismiss: model.dismissAlert);
        return PopScope(
          canPop: !model.handlesBack,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) model.back();
          },
          child: AnimatedSwitcher(
            duration: Duration(milliseconds: still ? 120 : 200),
            child: KeyedSubtree(key: ValueKey(step.id), child: _screen(model, step, alert)),
          ),
        );
      },
    );
  }
}
