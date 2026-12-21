import 'package:flutter/material.dart';

import '../../../../core/design_system.dart';
import '../../../../core/halo/halo_scene.dart';
import '../../../../core/theme/tokens.dart';
import '../../widgets/flow_page.dart';

/// First launch: what the app is, and the two ways in.
class WelcomeStep extends StatelessWidget {
  const WelcomeStep({super.key, required this.onFind, required this.onDemo, this.alert});

  final VoidCallback onFind;
  final VoidCallback onDemo;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return FlowPage(
      alert: alert,
      actions: [
        OhButton('Find my halo', height: 64, onTap: onFind),
        const SizedBox(height: 6),
        OhButton('Look around in demo mode', kind: OhButtonKind.quiet, onTap: onDemo),
        const SizedBox(height: 8),
        Text('A free community app for SmartHalo 2.', style: oh.fine, textAlign: TextAlign.center),
      ],
      children: const [
        FlowHalo(size: 300, top: 72, scene: HaloScene.off()),
        FlowWords(
          'Your halo\nstill works.',
          'Its maker switched the servers off in 2021. OpenHalo talks to it directly over Bluetooth. '
              'No account, no cloud.',
        ),
      ],
    );
  }
}
