import 'package:flutter/material.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../../../app/app_scope.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/theme/tokens.dart';
import '../widgets/home_sheet.dart';

/// The front light: on or off, steady or blinking, how bright, and whether the device switches
/// it by itself. Open it with [showHomeSheet].
class LightSheet extends StatefulWidget {
  const LightSheet({super.key});

  @override
  State<LightSheet> createState() => _LightSheetState();
}

class _LightSheetState extends State<LightSheet> {
  /// The brightness under the finger; sent to the device when the finger lifts.
  double? _dragged;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final halo = AppScope.of(context).halo;
    return ListenableBuilder(
      listenable: halo,
      builder: (context, _) {
        final on = halo.lightOn;
        final blinking = halo.lightMode == LightMode.blinking;
        return HomeSheetFrame(
          scene: on ? HaloScene.light(blinking: blinking) : const HaloScene.idle(),
          children: [
            OhRow.toggle(
              title: 'Front light',
              detail: on ? (blinking ? 'On, blinking' : 'On, steady') : 'Off',
              strong: true,
              value: on,
              color: oh.beam,
              onChanged: (value) => halo.attempt(() => halo.setLight(value)),
            ),
            const SizedBox(height: 14),
            OhSegments<LightMode>(
              options: const {LightMode.steady: 'Steady', LightMode.blinking: 'Blinking'},
              value: halo.lightMode,
              color: oh.beam,
              onChanged: (mode) => halo.attempt(() => halo.setLightSettings(mode: mode)),
            ),
            const SizedBox(height: 14),
            OhSlider(
              label: 'Brightness',
              value: _dragged ?? halo.lightBrightness.toDouble(),
              min: 10,
              max: 100,
              format: (value) => '${value.round()}%',
              onChanged: (value) => setState(() => _dragged = value.roundToDouble()),
              onChangeEnd: (value) async {
                final percent = value.round();
                await halo.attempt(() => halo.setLightSettings(brightness: percent));
                if (mounted) setState(() => _dragged = null);
              },
            ),
            const SizedBox(height: 14),
            OhRow.toggle(
              title: 'Only while moving',
              detail: 'On when you ride, off when you stop.',
              value: halo.saved?.lightAuto ?? false,
              onChanged: (value) => halo.attempt(() => halo.setLightAuto(value)),
            ),
          ],
        );
      },
    );
  }
}
