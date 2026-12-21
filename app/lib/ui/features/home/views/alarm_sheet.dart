import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../../../app/app_scope.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/theme/tokens.dart';
import '../widgets/home_sheet.dart';
import 'tap_code.dart';

/// The alarm: armed or not, how easily it reacts, the tap code that disarms it, and a way to
/// hear it. Open it with [showHomeSheet].
class AlarmSheet extends StatelessWidget {
  const AlarmSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final halo = AppScope.of(context).halo;
    void open(Widget screen) =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    return ListenableBuilder(
      listenable: halo,
      builder: (context, _) {
        final saved = halo.saved;
        final armed = saved?.alarmArmed ?? false;
        final code = saved?.tapCode ?? '';
        final hasCode = code.isNotEmpty;
        return HomeSheetFrame(
          scene: armed ? const HaloScene.alarmArmed() : const HaloScene.idle(),
          children: [
            OhRow.toggle(
              title: 'Alarm',
              detail: armed
                  ? 'Armed. Tap your code on the device to disarm.'
                  : hasCode
                  ? 'Off'
                  : 'Off. Choose a tap code to arm it.',
              strong: true,
              value: armed,
              color: oh.stop,
              onChanged: (value) {
                // The device cannot be disarmed by hand without a code, so the code comes first.
                if (value && !hasCode) {
                  open(const TapCodeScreen(arm: true));
                } else {
                  unawaited(halo.attempt(() => halo.setAlarm(armed: value)));
                }
              },
            ),
            const SizedBox(height: 18),
            const OhCaps('Sensitivity'),
            const SizedBox(height: 14),
            Opacity(
              opacity: hasCode ? 1 : 0.38,
              child: OhSegments<bool>(
                options: const {true: 'Vigilant', false: 'Lenient'},
                value: saved?.alarmVigilant ?? false,
                onChanged: hasCode
                    ? (vigilant) =>
                          halo.attempt(() => halo.setAlarm(armed: armed, vigilant: vigilant))
                    : null,
              ),
            ),
            const SizedBox(height: 8),
            const FinePrint('Vigilant reacts to a nudge, Lenient to real movement.'),
            const SizedBox(height: 8),
            OhRow(
              title: 'Tap code',
              minHeight: 56,
              onTap: () => open(hasCode ? const TapSavedScreen() : const TapCodeScreen()),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasCode)
                    TapMarks(code, color: oh.text2)
                  else
                    Text('Not set', style: oh.body.copyWith(fontSize: 15, color: oh.text2)),
                  const SizedBox(width: 14),
                  OhIcon(OhIcons.chevron, size: 20, stroke: 2, color: oh.text2),
                ],
              ),
            ),
            const SizedBox(height: 4),
            OhButton(
              'Try the alarm',
              kind: OhButtonKind.secondary,
              icon: OhIcons.play,
              // Only the warning: the siren is the real one at full volume and counts as a trigger.
              onTap: () => halo.attempt(() => halo.alarmDemo(AlarmDemo.warning)),
            ),
            const SizedBox(height: 10),
            const FinePrint('Plays the warning sound only.', center: true),
          ],
        );
      },
    );
  }
}
