import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/app_scope.dart';
import '../../../../app/routes.dart';
import '../../../../halo/halo_command.dart';
import '../../../../halo/halo_controller.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_face.dart';
import '../../../core/halo/halo_numeral.dart';
import '../../../core/halo/halo_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../view_models/home_status.dart';
import '../widgets/home_header.dart';
import '../widgets/home_parts.dart';
import '../widgets/home_sheet.dart';
import 'alarm_sheet.dart';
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
        final status = HomeStatus.of(halo);
        final demo = status.demo;
        final face = HaloNumeral(
          status.numeral,
          unit: status.unit,
          size: status.numeralSize * k,
          caption: status.caption,
          captionColor: status.captionWarning ? oh.stray : null,
        );

        return OhPage(
          scroll: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (demo) ...[const Center(child: DemoMarker()), const SizedBox(height: 12)],
              HomeHeader(
                name: halo.saved?.name ?? 'SmartHalo',
                status: status.connection.label,
                dot: switch (status.connection) {
                  HomeConnection.simulated => oh.text3,
                  HomeConnection.lowBattery => oh.stray,
                  HomeConnection.connected => oh.go,
                },
                glow: !demo,
                onSettings: () => context.open<void>(AppRoute.settings),
              ),
              SizedBox(height: status.haloTop),
              Center(
                // While a sheet is open its own halo takes over, so this one fades out whole.
                child: AnimatedOpacity(
                  opacity: _sheetOpen ? 0 : 1,
                  duration: Duration(
                    milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 200,
                  ),
                  child: HaloSlot(
                    size: status.haloSize * k,
                    scene: status.scene,
                    child: HaloFace(size: status.haloSize * k, child: face),
                  ),
                ),
              ),
              if (status.mode == HomeMode.recap)
                ..._recap(oh, halo, status)
              else ...[
                ..._message(oh, halo, status),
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
                ] else if (context.canOpen(AppRoute.destination)) ...[
                  const SizedBox(height: 28),
                  WhereToPill(onTap: () => context.open<void>(AppRoute.destination)),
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
  List<Widget> _recap(Oh oh, HaloController halo, HomeStatus status) => [
    const SizedBox(height: 32),
    Semantics(
      header: true,
      child: Text(status.title!, textAlign: TextAlign.center, style: oh.headline(26)),
    ),
    const SizedBox(height: 12),
    Text(status.message!, textAlign: TextAlign.center, style: oh.lead),
    const SizedBox(height: 24),
    const Spacer(),
    OhButton('Got it', height: 64, onTap: halo.dismissAlarmRecap),
  ];

  /// What Home says under the halo, outside the recap.
  List<Widget> _message(Oh oh, HaloController halo, HomeStatus status) => switch (status.mode) {
    HomeMode.recap => const [],
    HomeMode.failed => [const SizedBox(height: 28), HomeRefusal(halo: halo)],
    HomeMode.demo => [
      const SizedBox(height: 24),
      Text(
        status.message!,
        textAlign: TextAlign.center,
        style: oh.lead.copyWith(fontSize: 15, height: 1.5),
      ),
    ],
    HomeMode.lowBattery => [
      const SizedBox(height: 28),
      Semantics(
        header: true,
        child: Text(status.title!, textAlign: TextAlign.center, style: oh.headline(24)),
      ),
      const SizedBox(height: 10),
      Text(status.message!, textAlign: TextAlign.center, style: oh.lead),
    ],
    HomeMode.light || HomeMode.ready => [
      const SizedBox(height: 28),
      Text(
        status.message!,
        textAlign: TextAlign.center,
        style: oh.bodyMuted.copyWith(fontSize: 15),
      ),
    ],
  };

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
                    onTap: () => halo.attempt(() => halo.setLight(!halo.lightOn)),
                  ),
                ),
              ),
              OhRoundControl(
                icon: OhIcons.shield,
                label: 'Alarm',
                ring: halo.saved?.alarmArmed ?? false ? oh.stop : null,
                onTap: () => _openSheet(const AlarmSheet()),
              ),
              OhRoundControl(
                icon: OhIcons.horn,
                label: 'Horn',
                onTap: () => halo.attempt(halo.horn),
              ),
              OhRoundControl(
                icon: OhIcons.bell,
                label: 'Chime',
                onTap: () => halo.attempt(halo.chime),
              ),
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
