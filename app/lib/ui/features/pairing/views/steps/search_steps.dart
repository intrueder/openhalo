import 'package:flutter/material.dart';

import '../../../../../halo/data/halo_scan.dart';
import '../../../../core/design_system.dart';
import '../../../../core/halo/halo_scene.dart';
import '../../../../core/theme/tokens.dart';
import '../../view_models/pairing_step.dart';
import '../../widgets/flow_page.dart';

/// The search is running and nothing has answered yet.
class SearchingStep extends StatelessWidget {
  const SearchingStep({super.key, required this.onHelp, this.alert});

  final VoidCallback onHelp;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return FlowPage(
      alert: alert,
      actions: [
        Semantics(
          liveRegion: true,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            decoration: BoxDecoration(color: oh.raised, borderRadius: BorderRadius.circular(32)),
            child: Text('Searching…', style: oh.bodyMuted),
          ),
        ),
        const SizedBox(height: 6),
        OhButton("It isn't showing up", kind: OhButtonKind.quiet, onTap: onHelp),
      ],
      children: const [
        FlowHalo(size: 300, top: 72, scene: HaloScene.searching()),
        FlowWords(
          'Looking for\nyour halo',
          'Keep it within a couple of metres. If it has been stored a while, plug it in first.',
        ),
      ],
    );
  }
}

/// Nothing answered: the two reasons a halo stays invisible.
class NotFoundStep extends StatelessWidget {
  const NotFoundStep({super.key, required this.onRetry, required this.searching, this.alert});

  final VoidCallback onRetry;

  /// A quiet search is running right now.
  final bool searching;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    Widget number(String n) => Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: oh.raised, shape: BoxShape.circle),
      child: Text(n, style: oh.num(18), textScaler: TextScaler.noScaling),
    );
    return FlowPage(
      alert: alert,
      actions: [
        OhButton('Search again', height: 64, onTap: onRetry),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Center(
            child: Text(
              searching
                  ? 'Still searching quietly in the background'
                  : 'Searching again quietly in a moment',
              style: oh.note.copyWith(color: oh.text3),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
      children: [
        const FlowHalo(size: 200, top: 44, scene: HaloScene.off()),
        const FlowWords(
          'Nothing nearby yet',
          'That is normal after years in a drawer. A halo stays invisible in two situations:',
          top: 40,
          gap: 12,
        ),
        const SizedBox(height: 28),
        FlowPoint(
          mark: number('1'),
          title: 'The battery is empty',
          text: 'Plug it into USB. It appears here by itself once it has a little charge.',
        ),
        const SizedBox(height: 22),
        FlowPoint(
          mark: number('2'),
          title: 'The alarm is on standby',
          text:
              'An armed halo keeps quiet over Bluetooth. Give it a tap to wake it, then search again.',
        ),
      ],
    );
  }
}

/// The devices in range, closest first.
class FoundStep extends StatelessWidget {
  const FoundStep({
    super.key,
    required this.found,
    required this.searching,
    required this.onPick,
    required this.onRetry,
    this.alert,
  });

  final List<FoundHalo> found;
  final bool searching;
  final ValueChanged<FoundHalo> onPick;
  final VoidCallback onRetry;
  final Widget? alert;

  static const _counts = [
    'No',
    'One',
    'Two',
    'Three',
    'Four',
    'Five',
    'Six',
    'Seven',
    'Eight',
    'Nine',
  ];

  static String _distance(int rssi) => rssi >= -60
      ? 'Very close · strong signal'
      : rssi >= -72
      ? 'Close · good signal'
      : rssi >= -84
      ? 'A few metres away · weaker signal'
      : 'Far away · faint signal';

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final count = found.length;
    final words = count < _counts.length ? _counts[count] : '$count';
    return FlowPage(
      alert: alert,
      actions: [
        if (searching && count > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'The closest one is listed first.',
              style: oh.note.copyWith(color: oh.text3, height: 1.45),
              textAlign: TextAlign.center,
            ),
          )
        else
          OhButton('Search again', kind: OhButtonKind.quiet, onTap: onRetry),
      ],
      children: [
        FlowHalo(
          size: 200,
          top: 44,
          scene: const HaloScene.idle(),
          child: Text('$count', style: oh.num(72), textScaler: TextScaler.noScaling),
        ),
        FlowWords(
          'There you are',
          count == 1
              ? 'One device is in range.'
              : '$words devices are in range. The closest is first.',
          top: 40,
          gap: 12,
        ),
        const SizedBox(height: 28),
        for (final (i, halo) in found.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          _FoundRow(
            name: halo.label,
            detail: _distance(halo.rssi),
            rssi: halo.rssi,
            first: i == 0,
            onTap: () => onPick(halo),
          ),
        ],
      ],
    );
  }
}

/// One device of the list: its signal, its name and how far away it seems.
class _FoundRow extends StatelessWidget {
  const _FoundRow({
    required this.name,
    required this.detail,
    required this.rssi,
    required this.first,
    required this.onTap,
  });

  final String name;
  final String detail;
  final int rssi;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.card),
          boxShadow: first && !oh.light
              ? [BoxShadow(color: oh.beam.withValues(alpha: 0.10), blurRadius: 40)]
              : const [],
        ),
        child: OhPanel(
          radius: 28,
          color: first ? oh.raised : oh.surface,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Row(
              children: [
                SignalBars(rssi),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: oh.strong),
                      const SizedBox(height: 3),
                      Text(detail, style: oh.note.copyWith(height: 1.3)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OhIcon(OhIcons.chevron, size: 20, stroke: 2, color: oh.text2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
