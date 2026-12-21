/// The smaller parts of Home: the demo marker, the "Where to?" pill and the refusal card.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../halo/halo_command.dart';
import '../../../../halo/halo_controller.dart';
import '../../../../halo/halo_log.dart' show logLine;
import '../../../core/design_system.dart';
import '../../../core/theme/tokens.dart';

/// The quiet, persistent sign that nothing on the screen is real.
class DemoMarker extends StatelessWidget {
  const DemoMarker({super.key});

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: oh.text2, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: oh.text2, width: 1.5),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                'DEMO · NO DEVICE CONNECTED',
                style: oh.label.copyWith(
                  fontWeight: FontWeight.w600,
                  fontVariations: const [FontVariation('wght', 600)],
                  letterSpacing: 0.78,
                  color: oh.text2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The pill that starts a ride.
class WhereToPill extends StatelessWidget {
  const WhereToPill({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      child: OhPanel(
        radius: 34,
        color: oh.light ? oh.surface : null,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              OhIcon(OhIcons.pin, color: oh.go, stroke: 2),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Where to?',
                  style: oh.body.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    fontVariations: const [FontVariation('wght', 500)],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How a command that the device turned down, or that failed, appears.
class HomeRefusal extends StatefulWidget {
  const HomeRefusal({super.key, required this.halo});

  final HaloController halo;

  @override
  State<HomeRefusal> createState() => _HomeRefusalState();
}

class _HomeRefusalState extends State<HomeRefusal> {
  bool _copied = false;

  String get _title => switch (widget.halo.refused) {
    null => "That didn't go through",
    HaloCommand.light => "The light didn't change",
    HaloCommand.lightSettings => "The light settings weren't changed",
    HaloCommand.alarm =>
      widget.halo.saved?.alarmArmed ?? false
          ? "The alarm wasn't changed"
          : "The alarm wasn't armed",
    HaloCommand.alarmDemo => "The alarm didn't play",
    HaloCommand.horn => "The horn didn't sound",
    HaloCommand.sound => "The chime didn't play",
    HaloCommand.message => "The text wasn't shown",
    _ => 'The halo turned that down',
  };

  Future<void> _copy() async {
    final halo = widget.halo;
    final recent = halo.log.skip(halo.log.length > 20 ? halo.log.length - 20 : 0).map(logLine);
    await Clipboard.setData(
      ClipboardData(text: '${halo.refused?.label ?? 'error'}: ${halo.error}\n${recent.join('\n')}'),
    );
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final halo = widget.halo;
    return OhAlertCard(
      padding: const EdgeInsets.all(22),
      crossAxisAlignment: CrossAxisAlignment.start,
      iconPadding: const EdgeInsets.only(top: 2),
      // Tucked into the corner, so that the message can be put away without taking room.
      dismissOffset: const Offset(12, -12),
      onDismiss: halo.clearError,
      footer: ButtonPair(
        OhButton(
          'Try again',
          height: 56,
          onTap: () {
            halo.clearError();
            unawaited(halo.retryLast());
          },
        ),
        OhButton(
          _copied ? 'Copied' : 'Copy details',
          kind: OhButtonKind.secondary,
          height: 56,
          onTap: _copy,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_title, style: oh.heading),
          const SizedBox(height: 6),
          Text(
            halo.refused != null
                ? 'The halo turned the command down. That usually means it is still starting up. '
                      'Give it a few seconds and try again.'
                : halo.error ?? '',
            style: oh.lead.copyWith(fontSize: 15, height: 1.45),
          ),
        ],
      ),
    );
  }
}
