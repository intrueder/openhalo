import 'package:flutter/material.dart';

import '../../../../../core/permissions.dart';
import '../../../../core/design_system.dart';
import '../../../../core/halo/halo_scene.dart';
import '../../../../core/theme/tokens.dart';
import '../../widgets/flow_page.dart';

/// What one step of the permissions walkthrough says.
class _PermissionCopy {
  const _PermissionCopy(this.icon, this.title, this.reason, this.without, this.allow);

  final String icon;
  final String title;
  final String reason;
  final String without;
  final String allow;

  static _PermissionCopy of(AppPermission permission) => switch (permission) {
    AppPermission.bluetooth => const _PermissionCopy(
      pairingIconBluetooth,
      'Nearby devices',
      'OpenHalo finds and talks to your halo over Bluetooth.',
      'Without it you can still look around in demo mode.',
      'Allow nearby devices',
    ),
    AppPermission.location => const _PermissionCopy(
      OhIcons.pin,
      'Your location',
      'Navigation needs your position to show the next turn on the ring.',
      'Choose "all the time" to keep turns coming with the phone in your pocket. Without it, compass and '
          'navigation stay off.',
      'Allow location',
    ),
    AppPermission.notifications => const _PermissionCopy(
      OhIcons.bell,
      'Notifications',
      'Shows the next turn on your lock screen, and tells you if the alarm went off.',
      'Without it, open the app to see.',
      'Allow notifications',
    ),
    AppPermission.phone => const _PermissionCopy(
      OhIcons.phone,
      'Phone calls',
      'The ring can glow when someone calls you.',
      'Without it calls stay on the phone only.',
      'Allow phone state',
    ),
  };
}

/// One permission, with its reason, before Android's own dialog.
class PermissionStep extends StatelessWidget {
  const PermissionStep({
    super.key,
    required this.permission,
    required this.caption,
    required this.progress,
    required this.onAllow,
    required this.skipLabel,
    required this.onSkip,
    this.allowLabel,
    this.extraNote,
    this.alert,
  });

  final AppPermission permission;
  final String caption;
  final double progress;
  final VoidCallback onAllow;
  final String skipLabel;
  final VoidCallback onSkip;

  /// Replaces the step's own label, for "Open Android settings".
  final String? allowLabel;

  /// Replaces the "without it" sentence.
  final String? extraNote;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final copy = _PermissionCopy.of(permission);
    return FlowPage(
      alert: alert,
      actions: [
        OhButton(allowLabel ?? copy.allow, height: 64, onTap: onAllow),
        const SizedBox(height: 6),
        OhButton(skipLabel, kind: OhButtonKind.quiet, onTap: onSkip),
      ],
      children: [
        OhCaps(caption),
        FlowHalo(
          size: 240,
          top: 56,
          scene: HaloScene.progress(progress, hue: HaloHue.beam),
          child: OhIcon(copy.icon, size: 64, stroke: 1.5, color: oh.text),
        ),
        FlowWords(copy.title, copy.reason, top: 48, note: extraNote ?? copy.without),
      ],
    );
  }
}

/// Bluetooth is switched off, or this phone has none.
class BluetoothOffStep extends StatelessWidget {
  const BluetoothOffStep({
    super.key,
    required this.unsupported,
    required this.onTurnOn,
    required this.onDemo,
    this.alert,
  });

  final bool unsupported;
  final VoidCallback onTurnOn;
  final VoidCallback onDemo;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return FlowPage(
      alert: alert,
      actions: [
        if (!unsupported) ...[
          OhButton('Turn on Bluetooth', height: 64, onTap: onTurnOn),
          const SizedBox(height: 6),
        ],
        OhButton('Look around in demo mode', kind: OhButtonKind.quiet, onTap: onDemo),
      ],
      children: [
        FlowHalo(
          size: 300,
          top: 72,
          scene: const HaloScene.off(),
          child: OhIcon(pairingIconBluetoothOff, size: 72, stroke: 1.5, color: oh.text2),
        ),
        FlowWords(
          unsupported ? 'No Bluetooth on this phone' : 'Bluetooth is off',
          'It is the only way the app reaches the device. Nothing is sent anywhere else.',
        ),
      ],
    );
  }
}
