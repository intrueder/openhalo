import 'package:flutter/material.dart';

import '../../../../core/design_system.dart';
import '../../../../core/halo/halo_scene.dart';
import '../../widgets/flow_page.dart';

/// The link is being set up; the ring fills as it gets further.
class ConnectingStep extends StatelessWidget {
  const ConnectingStep({
    super.key,
    required this.title,
    required this.text,
    required this.progress,
    this.onCancel,
  });

  final String title;
  final String text;
  final double progress;

  /// Null where stopping half-way would lose something.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return FlowPage(
      actions: [
        if (onCancel != null)
          OhButton('Cancel', kind: OhButtonKind.quiet, onTap: onCancel)
        else
          const SizedBox(height: 52),
      ],
      children: [
        FlowHalo(size: 300, top: 72, scene: HaloScene.connecting(progress)),
        FlowWords(title, text),
      ],
    );
  }
}

/// The celebration: every light comes on.
class PairedStep extends StatelessWidget {
  const PairedStep({super.key, required this.onDone, this.alert});

  final VoidCallback onDone;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    return FlowPage(
      alert: alert,
      actions: [OhButton('Take a look', height: 64, onTap: onDone)],
      children: const [
        FlowHalo(size: 340, top: 92, scene: HaloScene.ignite()),
        FlowWords(
          'Welcome back.',
          'Your halo is paired with this phone.',
          top: 72,
          size: 40,
          centered: true,
        ),
      ],
    );
  }
}
