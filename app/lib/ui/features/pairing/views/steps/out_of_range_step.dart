import 'package:flutter/material.dart';

import '../../../../core/design_system.dart';
import '../../../../core/halo/halo_scene.dart';
import '../../../../core/theme/tokens.dart';
import '../../widgets/flow_page.dart';
import '../../widgets/flow_parts.dart';

/// A paired halo that does not answer.
class OutOfRangeStep extends StatelessWidget {
  const OutOfRangeStep({
    super.key,
    required this.name,
    required this.battery,
    required this.retrying,
    required this.automatic,
    required this.alarmArmed,
    required this.onRetry,
    required this.onForget,
    this.alert,
  });

  final String name;

  /// The last battery level the device reported, if it was connected since the app started.
  final int? battery;
  final bool retrying;

  /// The app tries again by itself.
  final bool automatic;
  final bool alarmArmed;
  final VoidCallback onRetry;
  final VoidCallback onForget;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final reach = automatic
        ? 'It reconnects by itself once you are within a few metres.'
        : 'Bring the phone within a few metres and look again.';
    final kept = alarmArmed
        ? 'Nothing was lost; the alarm stays armed on the device.'
        : 'Nothing was lost.';
    return FlowPage(
      alert: alert,
      actions: [
        if (retrying) ...[
          const StatusPanel(
            title: 'Trying again by itself',
            detail: 'It connects as soon as the halo is in reach.',
          ),
          const SizedBox(height: 6),
        ],
        OhButton('Look for it now', height: 68, onTap: onRetry),
        const SizedBox(height: 6),
        OhButton('Forget this halo', kind: OhButtonKind.quiet, onTap: onForget),
      ],
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(name, style: oh.heading, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: oh.text2, width: 1.5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Out of range', style: oh.small)),
                ],
              ),
            ],
          ),
        ),
        FlowHalo(
          size: 320,
          top: 36,
          scene: const HaloScene.off(),
          child: battery == null
              ? OhIcon(pairingIconBluetoothOff, size: 72, stroke: 1.5, color: oh.text3)
              : OhNumeral('$battery', unit: '%', caption: 'Battery, last known', color: oh.text3),
        ),
        FlowWords(
          'Your halo is out of reach',
          '$reach $kept',
          top: 32,
          size: 24,
          gap: 10,
          centered: true,
        ),
      ],
    );
  }
}
