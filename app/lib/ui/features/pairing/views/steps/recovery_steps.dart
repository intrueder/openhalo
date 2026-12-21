import 'package:flutter/material.dart';

import '../../../../core/design_system.dart';
import '../../../../core/halo/halo_scene.dart';
import '../../../../core/theme/tokens.dart';
import '../../widgets/flow_page.dart';
import '../../widgets/flow_parts.dart';

/// The reset is sent; the device applies it when it restarts, which only the user can cause.
class RestartStep extends StatelessWidget {
  const RestartStep({super.key, required this.watching, required this.onStuck, this.alert});

  /// The app looks for the device by itself.
  final bool watching;
  final VoidCallback onStuck;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    Widget icon(String markup) => Padding(
      padding: const EdgeInsets.only(top: 2),
      child: OhIcon(markup, size: 28, color: oh.text),
    );
    return FlowPage(
      alert: alert,
      actions: [
        if (watching)
          const StatusPanel(
            title: 'Watching for it',
            detail: 'You can close the app. Step 3 opens by itself.',
          )
        else
          const StatusPanel(
            title: 'Waiting for the restart',
            detail: 'Come back here once the device is on again.',
            hollow: true,
          ),
        const SizedBox(height: 6),
        OhButton(
          watching ? 'I restarted it and nothing happened' : 'I restarted it',
          kind: OhButtonKind.quiet,
          onTap: onStuck,
        ),
      ],
      children: [
        const OhCaps('Recovery · step 2 of 3'),
        const FlowHalo(
          size: 160,
          top: 24,
          scene: HaloScene.progress(1 / 3, hue: HaloHue.beam),
          child: _Fraction(1, size: 44),
        ),
        const FlowWords(
          'Now it needs a restart',
          "This can't be done over Bluetooth, so it happens on the device. Either way works. Take your time; this "
              'screen will be here.',
          top: 28,
          size: 30,
          gap: 12,
        ),
        const SizedBox(height: 24),
        FlowPoint(
          mark: icon(OhIcons.battery),
          title: 'Slow, no tools',
          text: 'Leave it unplugged until the battery runs empty, then charge it again.',
        ),
        const SizedBox(height: 20),
        FlowPoint(
          mark: icon(OhIcons.plug),
          title: 'Fast, needs a screwdriver',
          text: 'Open the case, unplug the battery, count to ten, plug it back in.',
        ),
      ],
    );
  }
}

/// Finishing by hand, for when the app did not notice the restart by itself.
class FinishStep extends StatelessWidget {
  const FinishStep({
    super.key,
    required this.name,
    required this.notYet,
    required this.onFinish,
    required this.onBack,
    required this.onLeave,
    this.alert,
  });

  final String name;

  /// The last try found the device still locked: it has not restarted.
  final bool notYet;
  final VoidCallback onFinish;
  final VoidCallback onBack;
  final VoidCallback onLeave;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    return FlowPage(
      alert: alert,
      actions: [
        if (notYet) ...[
          const StatusPanel(
            title: 'Still locked',
            detail: 'It answered, but it has not restarted yet.',
            hollow: true,
          ),
          const SizedBox(height: 14),
        ],
        OhButton('Finish pairing', height: 64, onTap: onFinish),
        const SizedBox(height: 14),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: OhButton('How to restart it', kind: OhButtonKind.quiet, onTap: onBack),
            ),
            Expanded(
              child: OhButton('Stop the recovery', kind: OhButtonKind.quiet, onTap: onLeave),
            ),
          ],
        ),
      ],
      children: [
        const OhCaps('Recovery · step 3 of 3'),
        const FlowHalo(
          size: 300,
          top: 44,
          scene: HaloScene.progress(2 / 3, hue: HaloHue.beam),
          child: _Fraction(2, size: 80),
        ),
        FlowWords(
          'One step left.',
          'If $name has restarted, it is ready for a fresh pairing. Keep the phone next to it.',
          top: 48,
          note:
              'Nothing happens? The restart only counts once the device lost all power: every light dark, then '
              'charged or plugged back in. A tap or a short charge does not restart it.',
        ),
      ],
    );
  }
}

/// The device came back after its restart and paired again by itself.
class RestartNoticedStep extends StatelessWidget {
  const RestartNoticedStep({super.key, required this.time, required this.onContinue, this.alert});

  /// When the app saw it, already in words: "07:52".
  final String time;
  final VoidCallback onContinue;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return FlowPage(
      alert: alert,
      actions: [
        StatusPanel(
          title: 'Restart noticed at $time',
          detail: 'Paired again with this phone',
          color: oh.go,
        ),
        const SizedBox(height: 6),
        OhButton('Go there now', kind: OhButtonKind.quiet, onTap: onContinue),
      ],
      children: const [
        OhCaps('Recovery · step 2 of 3 · done'),
        FlowHalo(
          size: 300,
          top: 44,
          scene: HaloScene.progress(2 / 3, hue: HaloHue.beam),
          child: _Fraction(2, size: 80),
        ),
        FlowWords('There it is.', 'Your halo restarted and is back in range.', top: 48),
      ],
    );
  }
}

/// "1/3" inside the halo: where the recovery stands.
class _Fraction extends StatelessWidget {
  const _Fraction(this.done, {required this.size});

  final int done;
  final double size;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Text.rich(
      TextSpan(
        text: '$done',
        style: oh.num(size),
        children: [
          TextSpan(
            text: '/3',
            style: oh.num(size, color: oh.text3),
          ),
        ],
      ),
      maxLines: 1,
      softWrap: false,
      semanticsLabel: 'Step $done of 3 done',
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
    );
  }
}
