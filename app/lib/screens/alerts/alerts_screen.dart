import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../alerts/alerts_controller.dart';
import '../../alerts/alerts_platform.dart';
import '../../app_scope.dart';
import '../../ui/halo.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets.dart';

part 'alerts_apps.dart';
part 'alerts_permissions.dart';

// A handset and a speech bubble; `OhIcons` has neither in this shape.
const _iconPhone =
    '<path d="M6 3h3l2 5-2.500 1.500a11 11 0 005 5L15 12l5 2v3a3 3 0 01-3 3A14 14 0 013 6a3 3 0 013-3z"/>';
const _iconMessage = '<path d="M4 5h16v11H9l-5 4z"/>';

/// The type sizes of the alert screens that the shared styles do not name.
extension _AlertsType on Oh {
  /// The typeface is a variable font: the axis has to follow the weight.
  TextStyle _semibold(TextStyle style) => style.copyWith(
    fontWeight: FontWeight.w600,
    fontVariations: const [FontVariation('wght', 600)],
  );

  TextStyle get rowStrong => _semibold(rowTitle);
  TextStyle get rowDetail => small.copyWith(height: 1.35);

  /// The paragraph colour: between text and text-2 (#C9D1D9 in the dark theme).
  Color get leadColor => Color.lerp(text, text2, 0.55)!;
  TextStyle get lead => body.copyWith(color: leadColor);
  TextStyle get cardText => body.copyWith(fontSize: 14, height: 1.45, color: leadColor);
  TextStyle get note => body.copyWith(fontSize: 14, height: 1.5, color: text2);
  TextStyle get display => title.copyWith(fontSize: 34, height: 1.12, letterSpacing: -0.02 * 34);
}

/// The Alerts screen: what the halo tells the rider about the phone, and what the phone tells
/// about the halo.
///
/// A switch here never asks Android for anything on its own: turning on an alert that needs a
/// permission first opens the screen that explains it.
class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> with WidgetsBindingObserver {
  AlertsController? _alerts;

  /// Android refused to show its notification dialog, or the user said no.
  bool _notificationsRefused = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_alerts != null) return;
    // The permissions may have changed in Android's settings since the app last looked.
    final alerts = _alerts = AppScope.of(context).get<AlertsController>();
    unawaited(alerts.refreshPermissions());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Also while a permission screen is on top of this one: it waits for the answer.
    if (state == AppLifecycleState.resumed) unawaited(_alerts?.refreshPermissions());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<T?> _push<T>(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<T>(builder: (_) => screen));

  Future<void> _setCalls(bool on) async {
    final alerts = _alerts!;
    if (on &&
        !alerts.phoneGranted &&
        await _push<bool>(_PhonePermissionScreen(alerts: alerts)) != true) {
      return;
    }
    await alerts.setCallsEnabled(on);
  }

  Future<void> _chooseApps() async {
    final alerts = _alerts!;
    if (!alerts.notificationAccessGranted &&
        await _push<bool>(_AccessPermissionScreen(alerts: alerts)) != true) {
      return;
    }
    if (mounted) await _push<void>(_AppsScreen(alerts: alerts));
  }

  /// For the two notifications the app itself posts. Android's own dialog is the explanation.
  Future<void> _setPosted(Future<void> Function(bool) set, bool on) async {
    final alerts = _alerts!;
    if (on && !alerts.notificationsGranted) {
      final granted = await alerts.requestNotificationPermission();
      if (mounted) setState(() => _notificationsRefused = !granted);
      if (!granted) return;
    }
    await set(on);
  }

  String? _messagesStatus(AlertsController alerts) {
    final apps = alerts.allowedPackages.length;
    if (!alerts.messagesEnabled || apps == 0) return null;
    if (!alerts.notificationAccessGranted) {
      return 'Notification access is off, so message alerts are paused.';
    }
    return apps == 1 ? 'On for 1 app.' : 'On for $apps apps.';
  }

  @override
  Widget build(BuildContext context) {
    final alerts = _alerts!;
    return ListenableBuilder(
      listenable: alerts,
      builder: (context, _) {
        final oh = Oh.of(context);
        final canPost = alerts.notificationsGranted;
        final status = _messagesStatus(alerts);
        return OhPage(
          scroll: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const OhBar(title: 'Alerts'),
              const SizedBox(height: 12),
              _AlertToggle(
                icon: _iconPhone,
                color: oh.call,
                title: 'Incoming calls',
                detail: 'Tap the device once to silence it.',
                // A permission taken away in Android's settings leaves the flag behind.
                value: alerts.callsEnabled && alerts.phoneGranted,
                onChanged: _setCalls,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: oh.surface,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: oh.light
                      ? const []
                      : [BoxShadow(color: oh.beam.withValues(alpha: 0.07), blurRadius: 44)],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        OhIcon(_iconMessage, size: 26, color: oh.text),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text('Messages and apps', style: oh.rowStrong),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                "A pulse for each message from the apps you pick. Only the app's name is read.",
                                style: oh.cardText,
                              ),
                              if (status != null) ...[
                                const SizedBox(height: 8),
                                Text(
                                  status,
                                  style: oh.cardText.copyWith(
                                    color: alerts.notificationAccessGranted ? oh.text2 : oh.stray,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    OhButton(
                      'Choose apps',
                      kind: OhButtonKind.secondary,
                      height: 56,
                      onTap: _chooseApps,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _AlertToggle(
                icon: OhIcons.rain,
                color: oh.rain,
                title: 'Rain ahead',
                detail: 'About 15 minutes before rain reaches you. Needs the internet.',
                value: alerts.rainEnabled,
                onChanged: alerts.setRainEnabled,
                minHeight: 92,
              ),
              const SizedBox(height: 20),
              const OhCaps('In the notification shade'),
              const SizedBox(height: 4),
              _AlertToggle(
                icon: OhIcons.bell,
                color: oh.beam,
                iconColor: oh.text,
                title: 'Halo status',
                detail: 'A notification while connected.',
                value: alerts.ongoingEnabled && canPost,
                onChanged: (on) => _setPosted(alerts.setOngoingEnabled, on),
              ),
              _AlertToggle(
                icon: OhIcons.battery,
                color: oh.stray,
                title: 'Low battery',
                detail:
                    "When the halo's battery is down to ${AlertsController.lowBatteryPercent}%.",
                value: alerts.lowBatteryEnabled && canPost,
                onChanged: (on) => _setPosted(alerts.setLowBatteryEnabled, on),
              ),
              if (_notificationsRefused && !canPost)
                Padding(
                  padding: const EdgeInsets.only(left: 40, top: 4),
                  child: Text(
                    "Android keeps OpenHalo's notifications off. Allow them in Android's settings for this app.",
                    style: oh.rowDetail.copyWith(color: oh.stray),
                  ),
                ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }
}

/// One alert: its icon in the colour the ring takes, what happens, and the switch.
class _AlertToggle extends StatelessWidget {
  const _AlertToggle({
    required this.icon,
    required this.color,
    required this.title,
    required this.detail,
    required this.value,
    required this.onChanged,
    this.iconColor,
    this.minHeight = 76,
  });

  final String icon;

  /// The icon's colour, unless [iconColor] says otherwise. The switch looks like every other one.
  final Color color;
  final Color? iconColor;
  final String title;
  final String detail;
  final bool value;
  final ValueChanged<bool> onChanged;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    // With large text the description takes the full width: beside the switch it would be a
    // column of single words.
    final roomy = MediaQuery.textScalerOf(context).scale(10) > 13;
    final symbol = OhIcon(icon, size: 26, color: iconColor ?? color);
    final name = Text(title, style: oh.rowStrong);
    final about = Text(detail, style: oh.rowDetail);
    const gap = SizedBox(width: 14);
    // The whole row is the control.
    final toggle = ExcludeSemantics(
      child: IgnorePointer(
        child: OhSwitch(value: value, onChanged: onChanged),
      ),
    );
    return MergeSemantics(
      child: Semantics(
        toggled: value,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            unawaited(HapticFeedback.selectionClick());
            onChanged(!value);
          },
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: roomy
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            symbol,
                            const SizedBox(width: 14),
                            Expanded(child: name),
                            gap,
                            toggle,
                          ],
                        ),
                        const SizedBox(height: 4),
                        about,
                      ],
                    )
                  : Row(
                      children: [
                        symbol,
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [name, const SizedBox(height: 2), about],
                          ),
                        ),
                        gap,
                        toggle,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
