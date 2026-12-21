import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/ui/core/design_system.dart';
import 'package:openhalo/ui/core/halo/halo_animator.dart';
import 'package:openhalo/ui/core/halo/halo_painter.dart';
import 'package:openhalo/ui/core/halo/halo_scene.dart';
import 'package:openhalo/ui/core/halo/halo_widgets.dart';
import 'package:openhalo/ui/core/theme/tokens.dart';

import 'support/harness.dart';

void main() {
  setUpAll(loadAppFonts);

  test('scenes light the expected lights', () {
    final turn = HaloScene.turn(angle: 90, distance: 0);
    expect(turn.span, 11);
    expect(turn.intensity(6, 0), 1, reason: 'light 6 sits at 90 degrees');
    expect(turn.intensity(18, 0), 0);
    expect(HaloScene.turn(angle: 90, distance: 300).span, 3);
    const half = HaloScene.progress(0.5);
    expect([half.intensity(11, 0), half.intensity(12, 0)], [1, 0]);
    const compass = HaloScene.compass(0);
    expect(
      [compass.intensity(0, 0), compass.intensity(1, 0), compass.intensity(2, 0)],
      [1, 0.25, 0],
    );
    const demo = HaloScene.demo();
    expect([demo.intensity(0, 0), demo.intensity(1, 0)], [0.5, 0]);
    expect(const HaloScene.idle().intensity(3, 1.2), closeTo(0.34, 0.001));
    const ignite = HaloScene.ignite();
    expect(ignite.intensity(23, 0.4), 0);
    expect(ignite.intensity(23, 0.6), 1);
  });

  test('a change of colour goes through unlit', () {
    final frame = HaloFrame();
    final animator = HaloAnimator(frame);
    for (var i = 0; i < 40; i++) {
      animator.step(HaloScene.turn(angle: 90, distance: 50), 0.016, Oh.dark);
    }
    expect(frame.color, Oh.dark.go);
    animator.step(const HaloScene.offRoute(200), 0.016, Oh.dark);
    expect(frame.color, Oh.dark.go, reason: 'still green while the lights fade out');
    for (var i = 0; i < 40; i++) {
      animator.step(const HaloScene.offRoute(200), 0.016, Oh.dark);
    }
    expect(frame.color, Oh.dark.stray);
  });

  testWidgets('each page paints its own halo, which moves with the page', (tester) async {
    final h = Harness();
    await h.show(
      tester,
      Builder(
        builder: (context) => OhPage(
          child: Column(
            children: [
              const HaloSlot(
                size: 320,
                child: OhNumeral('82', unit: '%', caption: 'Battery'),
              ),
              const Spacer(),
              OhButton(
                'Open',
                onTap: () {
                  unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const OhPage(
                          child: Align(alignment: Alignment.topRight, child: HaloSlot(size: 44)),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
    await h.shoot(tester, 'ui_halo_idle');
    final halo = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.foregroundPainter is HaloPainter,
    );
    final before = tester.getTopLeft(halo.first);
    await tester.tap(find.text('Open'));
    // Halfway through the push the first page has moved, and its halo with it.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getTopLeft(halo.first), isNot(before));
    await h.settle(tester, const Duration(seconds: 2));
    final sizes = tester
        .widgetList<CustomPaint>(halo)
        .map((w) => (w.foregroundPainter! as HaloPainter).frame.rect.width);
    expect(sizes, contains(closeTo(44, 0.5)));
    h.dispose();
  });

  testWidgets('components', (tester) async {
    final h = Harness();
    await h.show(
      tester,
      OhPage(
        scroll: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const OhBar(title: 'Components'),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final scene in [
                  const HaloScene.light(),
                  HaloScene.turn(angle: 90, distance: 60),
                  const HaloScene.offRoute(240),
                  const HaloScene.alarmArmed(),
                  const HaloScene.demo(),
                ])
                  StaticHalo(size: 64, scene: scene),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OhRoundControl(icon: OhIcons.light, label: 'Light', lit: true, onTap: () {}),
                OhRoundControl(
                  icon: OhIcons.shield,
                  label: 'Armed',
                  ring: Oh.dark.stop,
                  onTap: () {},
                ),
                OhRoundControl(icon: OhIcons.horn, label: 'Horn', onTap: () {}),
                OhRoundControl(icon: OhIcons.bell, label: 'Chime', onTap: () {}),
                OhRoundControl(icon: OhIcons.text, label: 'Text', onTap: () {}),
              ],
            ),
            const SizedBox(height: 16),
            OhRow.toggle(
              title: 'Front light',
              detail: 'On, steady',
              strong: true,
              value: true,
              onChanged: (_) {},
              color: Oh.dark.beam,
            ),
            OhSegments(
              options: const {0: 'Steady', 1: 'Blinking'},
              value: 0,
              onChanged: (_) {},
              color: Oh.dark.beam,
            ),
            const SizedBox(height: 14),
            OhSlider(
              label: 'Brightness',
              value: 70,
              min: 10,
              max: 100,
              onChanged: (_) {},
              format: (v) => '${v.round()}%',
            ),
            OhRow(title: 'Ring cards', value: '6 of 7', onTap: () {}),
            const OhCaps('App'),
            const SizedBox(height: 12),
            Row(
              children: [
                const TapMarks('slsl', slots: 5),
                const Spacer(),
                const OledPreview(lines: ['350 m', 'Rue Saint-Denis']),
                const SizedBox(width: 12),
                const SignalBars(-70),
              ],
            ),
            const SizedBox(height: 12),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                OhIcon.turn(OhIcons.turnRight, size: 72),
                OhIcon.turn(OhIcons.turnLeft, size: 72),
                OhIcon.turn(OhIcons.turnSlightRight, size: 72),
                OhIcon.turn(OhIcons.turnAround, size: 72),
              ],
            ),
            const Spacer(),
            OhButton('Erase and continue', onTap: () {}),
            const SizedBox(height: 6),
            OhButton('Not now', kind: OhButtonKind.quiet, onTap: () {}),
          ],
        ),
      ),
    );
    await h.shoot(tester, 'ui_components');
    h.dispose();
  });
}
