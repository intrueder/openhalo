import 'package:flutter/material.dart';

import '../../../../app/app_scope.dart';
import '../../../../halo/halo_controller.dart';
import '../../../../nav/format.dart';
import '../../../core/design_system.dart';
import '../../../core/theme/tokens.dart';

/// Things to make the device show, just for looking.
class DisplayToolsScreen extends StatefulWidget {
  const DisplayToolsScreen({super.key});

  /// How full the progress ring is drawn.
  static const progressPercent = 65;

  @override
  State<DisplayToolsScreen> createState() => _DisplayToolsScreenState();
}

class _DisplayToolsScreenState extends State<DisplayToolsScreen> {
  /// What was sent last, as two lines for the preview.
  List<String> _shown = const [];

  Future<void> _show(HaloController halo, List<String> lines, Future<void> Function() send) async {
    await send();
    if (mounted) setState(() => _shown = halo.error == null ? lines : const []);
  }

  String _clock(bool is24h) => formatClock(DateTime.now(), is24h: is24h, meridiem: false);

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final halo = scope.halo;
    return ListenableBuilder(
      listenable: halo,
      builder: (context, _) {
        final oh = Oh.of(context);
        final battery = halo.state?.batteryPercent;
        final tools = <(String, String, List<String>, Future<void> Function())>[
          ('Clock', OhIcons.clock, [_clock(scope.settings.is24h), 'clock'], halo.showClock),
          ('Logo', OhIcons.layers, ['SmartHalo', 'logo'], halo.showLogo),
          (
            'Battery',
            OhIcons.battery,
            [battery == null ? '–' : '$battery%', 'battery'],
            halo.showBattery,
          ),
          (
            'Progress ring',
            OhIcons.compass,
            ['${DisplayToolsScreen.progressPercent}%', 'progress'],
            () => halo.showProgress(DisplayToolsScreen.progressPercent),
          ),
          ('Touch tutorial', OhIcons.play, ['Taps', 'tutorial'], halo.touchTutorial),
        ];
        Widget tile(int i) {
          if (i >= tools.length) return const SizedBox.shrink();
          final (label, icon, lines, send) = tools[i];
          return Semantics(
            button: true,
            child: OhPanel(
              radius: 28,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              onTap: () => _show(halo, lines, send),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 68),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    OhIcon(icon, size: 26),
                    const SizedBox(height: 8),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: oh.body.copyWith(fontSize: 14, height: 18 / 14),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return OhPage(
          scroll: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const OhBar(title: 'Display tools'),
              const SizedBox(height: 28),
              Center(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: oh.line),
                  ),
                  child: OledPreview(width: 256 * screenScale(context), lines: _shown),
                ),
              ),
              const SizedBox(height: 10),
              FinePrint(_shown.isEmpty ? 'Nothing sent yet' : 'Last sent', center: true),
              const SizedBox(height: 32),
              const OhCaps('Show on the device'),
              const SizedBox(height: 12),
              for (var row = 0; row < tools.length; row += 3) ...[
                if (row > 0) const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = row; i < row + 3; i++) ...[
                      if (i > row) const SizedBox(width: 8),
                      Expanded(child: tile(i)),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: 24),
              OhRow.toggle(
                title: 'Touch sounds',
                detail: 'A soft click when the device feels a tap.',
                value: halo.saved?.touchSounds ?? true,
                onChanged: halo.setTouchSounds,
              ),
              if (halo.error != null) ...[
                const SizedBox(height: 12),
                FinePrint(halo.error!, center: true, color: oh.stop),
              ],
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }
}
