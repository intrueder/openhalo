/// The pages shown before Android is asked for the phone or notification permission.
library;

import 'package:flutter/material.dart';

import '../../../../alerts/alerts_controller.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/halo/halo_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../widgets/alerts_style.dart';

/// The page shown before Android is asked for the phone or notification permission: why the
/// app wants it.
class _PermissionPage extends StatelessWidget {
  const _PermissionPage({
    required this.caption,
    required this.icon,
    required this.title,
    required this.reason,
    required this.note,
    required this.allowLabel,
    required this.onAllow,
    this.problem,
  });

  final String caption;
  final String icon;
  final String title;
  final String reason;
  final String note;
  final String allowLabel;
  final VoidCallback onAllow;

  /// Replaces [note] when asking did not work.
  final String? problem;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return OhPage(
      scroll: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OhCaps(caption),
          const SizedBox(height: 56),
          Center(
            child: HaloSlot(
              size: 240,
              scene: const HaloScene.progress(0, hue: HaloHue.beam),
              child: OhIcon(icon, size: 64, stroke: 1.5, color: oh.text),
            ),
          ),
          const SizedBox(height: 48),
          Semantics(header: true, child: Text(title, style: oh.headline(34))),
          const SizedBox(height: 14),
          Text(reason, style: oh.lead),
          const SizedBox(height: 14),
          Semantics(
            liveRegion: problem != null,
            child: Text(
              problem ?? note,
              style: oh.note.copyWith(color: problem == null ? null : oh.stray),
            ),
          ),
          const Spacer(),
          const SizedBox(height: 16),
          OhButton(allowLabel, height: 64, onTap: onAllow),
          const SizedBox(height: 6),
          OhButton(
            'Not now',
            kind: OhButtonKind.quiet,
            onTap: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}

/// PermPhone: pops with true once Android grants the phone state.
class PhonePermissionScreen extends StatefulWidget {
  const PhonePermissionScreen({super.key, required this.alerts});

  final AlertsController alerts;

  @override
  State<PhonePermissionScreen> createState() => _PhonePermissionScreenState();
}

class _PhonePermissionScreenState extends State<PhonePermissionScreen> {
  bool _refused = false;

  Future<void> _allow() async {
    final granted = await widget.alerts.requestPhonePermission();
    if (!mounted) return;
    // After two refusals Android stops showing its dialog; the screen must not look dead then.
    granted ? Navigator.of(context).pop(true) : setState(() => _refused = true);
  }

  @override
  Widget build(BuildContext context) {
    return _PermissionPage(
      caption: 'Asked when you turn on call alerts',
      icon: AlertIcons.phone,
      title: 'Phone calls',
      reason:
          'So the ring can pulse when your phone rings. OpenHalo learns only that a call is coming in.',
      note: 'Without it, call alerts stay off.',
      problem: _refused
          ? "Android did not allow it. You can allow Phone for OpenHalo in Android's settings."
          : null,
      allowLabel: 'Allow phone state',
      onAllow: _allow,
    );
  }
}

/// PermAccess: sends the user to Android's settings page and pops with true when they come
/// back with the access switched on.
class AccessPermissionScreen extends StatefulWidget {
  const AccessPermissionScreen({super.key, required this.alerts});

  final AlertsController alerts;

  @override
  State<AccessPermissionScreen> createState() => _AccessPermissionScreenState();
}

class _AccessPermissionScreenState extends State<AccessPermissionScreen> {
  @override
  void initState() {
    super.initState();
    // The Alerts screen below reads the permissions again when the app resumes.
    widget.alerts.addListener(_onChange);
  }

  void _onChange() {
    if (!widget.alerts.notificationAccessGranted || !mounted) return;
    widget.alerts.removeListener(_onChange);
    Navigator.of(context).pop(true);
  }

  @override
  void dispose() {
    widget.alerts.removeListener(_onChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _PermissionPage(
      caption: 'Asked when you turn on message alerts',
      icon: AlertIcons.message,
      title: 'Notification access',
      reason:
          'So the ring can pulse when a message arrives from the apps you pick. Nothing is stored or sent.',
      note: 'Switch OpenHalo on in the Android page that opens, then come back.',
      allowLabel: 'Open Android settings',
      onAllow: widget.alerts.openNotificationAccessSettings,
    );
  }
}
