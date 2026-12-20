import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../halo_controller.dart';
import '../../ui/halo.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../settings/live_log_screen.dart';
import '../settings/settings_screen.dart';
import 'alarm_sheet.dart';
import 'home_parts.dart';
import 'home_sheet.dart';
import 'light_sheet.dart';
import 'text_screen.dart';

/// Home, shown while the device is connected: its state inside the halo, the five controls and
/// the way to a destination. The same screen shows the alarm recap, a refused command, a low
/// battery and the demo mode.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HaloController? _halo;
  HaloCommand? _lastRefused;

  /// A sheet holds the halo; the numeral that belongs inside it here is hidden meanwhile.
  bool _sheetOpen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final halo = AppScope.of(context).halo;
    if (identical(halo, _halo)) return;
    _halo?.removeListener(_onHalo);
    _halo = halo..addListener(_onHalo);
    _lastRefused = halo.refused;
  }

  @override
  void dispose() {
    _halo?.removeListener(_onHalo);
    super.dispose();
  }

  /// A refusal is felt as two short heavy pulses.
  void _onHalo() {
    final refused = _halo!.refused;
    if (refused != null && _lastRefused == null) {
      unawaited(HapticFeedback.heavyImpact());
      Timer(const Duration(milliseconds: 160), HapticFeedback.heavyImpact);
    }
    _lastRefused = refused;
  }

  Future<void> _openSheet(Widget sheet) async {
    setState(() => _sheetOpen = true);
    await showHomeSheet(context, builder: (_) => sheet);
    if (mounted) setState(() => _sheetOpen = false);
  }

  void _push(WidgetBuilder builder) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: builder));

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final halo = scope.halo;
    return ListenableBuilder(
      listenable: Listenable.merge([halo, scope.settings]),
      builder: (context, _) {
        final oh = Oh.of(context);
        final k = screenScale(context);
        final triggers = halo.alarmTriggers;
        final recap = triggers > 0;
        final failed = halo.error != null;
        final demo = halo.demo;
        final on = halo.lightOn;
        final low = halo.lowBattery;
        final blinking = halo.lightBlinking;

        final scene = recap
            ? const HaloScene(HaloKind.arc, hue: HaloHue.stop)
            : halo.refused != null
            ? const HaloScene.refused()
            : demo
            ? const HaloScene.demo()
            : on
            ? HaloScene.light(blinking: blinking)
            : low
            ? const HaloScene.lowBattery()
            : const HaloScene.idle();
        // Size of the halo, its distance from the header and the numeral in it, per state.
        final (double size, double top, double numeral) = recap
            ? (280, 28, 120)
            : failed
            ? (240, 20, 80)
            : demo
            ? (300, 24, 96)
            : (320, 36, 104);
        final battery = halo.state?.batteryPercent;
        final face = recap
            ? HaloNumeral(
                '$triggers',
                size: numeral * k,
                caption: triggers == 1 ? 'Alarm while away' : 'Alarms while away',
              )
            : HaloNumeral(
                battery == null ? '–' : '$battery',
                unit: battery == null ? null : '%',
                size: numeral * k,
                caption: demo
                    ? 'Battery, simulated'
                    : low
                    ? 'Battery low'
                    : 'Battery',
                captionColor: low && !demo ? oh.stray : null,
              );

        return OhPage(
          scroll: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (demo) ...[const Center(child: _DemoMarker()), const SizedBox(height: 12)],
              HomeHeader(
                name: halo.saved?.name ?? 'SmartHalo',
                status: demo
                    ? 'Simulated'
                    : low
                    ? 'Connected · battery low'
                    : 'Connected',
                dot: demo
                    ? oh.text3
                    : low
                    ? oh.stray
                    : oh.go,
                glow: !demo,
                onSettings: () => _push((_) => const SettingsScreen()),
              ),
              SizedBox(height: top),
              Center(
                // While a sheet is open its own halo takes over, so this one fades out whole.
                child: AnimatedOpacity(
                  opacity: _sheetOpen ? 0 : 1,
                  duration: Duration(
                    milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 200,
                  ),
                  child: HaloSlot(
                    size: size * k,
                    scene: scene,
                    child: HaloFace(size: size * k, child: face),
                  ),
                ),
              ),
              if (recap)
                ..._recap(oh, halo, triggers)
              else ...[
                if (failed) ...[
                  const SizedBox(height: 28),
                  _Refusal(halo: halo),
                ] else if (demo) ...[
                  const SizedBox(height: 24),
                  Text(
                    'A simulated halo. Nothing is sent to a device.',
                    textAlign: TextAlign.center,
                    style: oh.lead.copyWith(fontSize: 15, height: 1.5),
                  ),
                ] else if (low && !on) ...[
                  const SizedBox(height: 28),
                  Semantics(
                    header: true,
                    child: Text(
                      'Time to plug it in',
                      textAlign: TextAlign.center,
                      style: oh.headline(24),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Everything still works for now.',
                    textAlign: TextAlign.center,
                    style: oh.lead,
                  ),
                ] else ...[
                  const SizedBox(height: 28),
                  Text(
                    on
                        ? (blinking ? 'Front light on, blinking' : 'Front light on, steady')
                        : 'Ready to ride',
                    textAlign: TextAlign.center,
                    style: oh.bodyMuted.copyWith(fontSize: 15),
                  ),
                ],
                const SizedBox(height: 24),
                const Spacer(),
                _controls(oh, halo),
                if (demo) ...[
                  const SizedBox(height: 28),
                  ButtonPair(
                    OhButton(
                      'Leave demo',
                      kind: OhButtonKind.secondary,
                      height: 68,
                      onTap: halo.exitDemo,
                    ),
                    OhButton('Find my halo', height: 68, onTap: halo.exitDemo),
                  ),
                ] else if (scope.hasLink('destination')) ...[
                  const SizedBox(height: 28),
                  _WhereTo(onTap: () => _push(scope.links['destination']!)),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  /// The alarm recap under the halo: how often the alarm went off. The device reports the count,
  /// not the times.
  List<Widget> _recap(Oh oh, HaloController halo, int triggers) => [
    const SizedBox(height: 32),
    Semantics(
      header: true,
      child: Text(
        triggers == 1
            ? 'The alarm went off once while you were away'
            : 'The alarm went off $triggers times while you were away',
        textAlign: TextAlign.center,
        style: oh.headline(26),
      ),
    ),
    const SizedBox(height: 12),
    Text(
      '${triggers == 1 ? 'It stopped by itself.' : 'It stopped by itself each time.'}'
      '${halo.saved?.alarmArmed ?? false ? ' Your halo is still armed.' : ''}',
      textAlign: TextAlign.center,
      style: oh.lead,
    ),
    const SizedBox(height: 24),
    const Spacer(),
    OhButton('Got it', height: 64, onTap: halo.dismissAlarmRecap),
  ];

  Widget _controls(Oh oh, HaloController halo) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 364,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A tap switches the light; holding it opens its settings.
              Semantics(
                onLongPress: () => _openSheet(const LightSheet()),
                onLongPressHint: 'Light settings',
                child: GestureDetector(
                  onLongPress: () {
                    unawaited(HapticFeedback.selectionClick());
                    unawaited(_openSheet(const LightSheet()));
                  },
                  child: OhRoundControl(
                    icon: OhIcons.light,
                    label: 'Light',
                    lit: halo.lightOn,
                    onTap: () => attempt(() => halo.setLight(!halo.lightOn)),
                  ),
                ),
              ),
              OhRoundControl(
                icon: OhIcons.shield,
                label: 'Alarm',
                ring: halo.saved?.alarmArmed ?? false ? oh.stop : null,
                onTap: () => _openSheet(const AlarmSheet()),
              ),
              OhRoundControl(icon: OhIcons.horn, label: 'Horn', onTap: () => attempt(halo.horn)),
              OhRoundControl(icon: OhIcons.bell, label: 'Chime', onTap: () => attempt(halo.chime)),
              OhRoundControl(
                icon: OhIcons.text,
                label: 'Text',
                onTap: () => _push((_) => const HomeTextScreen()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension on HaloController {
  bool get lightBlinking => saved?.lightBlinking ?? false;
}

/// The quiet, persistent sign that nothing on the screen is real.
class _DemoMarker extends StatelessWidget {
  const _DemoMarker();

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
class _WhereTo extends StatelessWidget {
  const _WhereTo({required this.onTap});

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
class _Refusal extends StatefulWidget {
  const _Refusal({required this.halo});

  final HaloController halo;

  @override
  State<_Refusal> createState() => _RefusalState();
}

class _RefusalState extends State<_Refusal> {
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
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: oh.raised,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: oh.stop, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: OhIcon(OhIcons.warning, size: 26, stroke: 2, color: oh.stop),
                ),
                const SizedBox(width: 14),
                Expanded(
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
                ),
                // Tucked into the corner, so that the message can be put away without taking room.
                Transform.translate(
                  offset: const Offset(12, -12),
                  child: OhIconButton(OhIcons.close, label: 'Dismiss', onTap: halo.clearError),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ButtonPair(
              OhButton(
                'Try again',
                height: 56,
                onTap: () {
                  halo.clearError();
                  unawaited(retryLastAttempt());
                },
              ),
              OhButton(
                _copied ? 'Copied' : 'Copy details',
                kind: OhButtonKind.secondary,
                height: 56,
                onTap: _copy,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
