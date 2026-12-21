import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/ui/core/halo/halo_scene.dart';
import 'package:openhalo/ui/core/theme/tokens.dart';

/// Pins what [HaloScene] computes: the maths only, no widgets.
void main() {
  test('a turn widens from 3 to 11 lights over the last 300 metres', () {
    expect(HaloScene.turn(angle: 0, distance: 1000).span, 3);
    expect(HaloScene.turn(angle: 0, distance: 300).span, 3);
    expect(HaloScene.turn(angle: 0, distance: 150).span, 7);
    expect(HaloScene.turn(angle: 0, distance: 0).span, 11);
    expect(HaloScene.turn(angle: 0, distance: -10).span, 11);
    expect(HaloScene.turn(angle: 0, distance: 0).hue, HaloHue.go);
  });

  test('an arc lights the nearest lights, the short way round', () {
    const off = HaloScene.offRoute(45);
    expect(off.kind, HaloKind.arc);
    expect(off.hue, HaloHue.stray);
    expect(off.intensity(3, 0), 1);
    expect(off.intensity(4, 0), 0.5);
    expect(off.intensity(5, 0), 0);
    expect(off.label, 'Halo, off route');

    const compass = HaloScene.compass(0);
    expect(compass.intensity(0, 0), 1);
    expect(compass.intensity(1, 0), 0.25);
    expect(compass.intensity(23, 0), 0.25);
    expect(compass.intensity(2, 0), 0);
    expect(compass.label, 'Halo, direction');
  });

  test('progress fills the ring clockwise', () {
    const half = HaloScene.progress(0.5);
    expect(half.intensity(11, 0), 1);
    expect(half.intensity(12, 0), 0);
    expect(half.label, 'Halo, 50 percent');
    expect(const HaloScene.progress(0.51).intensity(12, 0), closeTo(0.24, 1e-9));
    expect(const HaloScene.connecting(1).intensity(23, 0), 1);
  });

  test('idle breathes, and rests at its mean when still', () {
    const idle = HaloScene.idle();
    expect(idle.intensity(0, 0, still: true), 0.255);
    expect(idle.intensity(0, 1.2), closeTo(0.34, 1e-9));
    expect(idle.animated, isTrue);
  });

  test('searching is a comet whose tail fades over nine lights', () {
    const searching = HaloScene.searching();
    expect(searching.intensity(0, 0), 1);
    expect(searching.intensity(23, 0), closeTo(64 / 81, 1e-9));
    expect(searching.intensity(1, 0), 0);
    expect(searching.intensity(0, 0, still: true), closeTo(0.4, 1e-9));
  });

  test('timed scenes: blinking light, armed alarm, refused command', () {
    const blinking = HaloScene.light(blinking: true);
    expect(blinking.intensity(0, 0.25), 1);
    expect(blinking.intensity(0, 0.75), 0.15);
    expect(blinking.animated, isTrue);
    expect(const HaloScene.light().animated, isFalse);
    expect(const HaloScene.light().intensity(7, 3), 1);

    const armed = HaloScene.alarmArmed();
    expect(armed.intensity(5, 0.1), 1);
    expect(armed.intensity(0, 1), 1);
    expect(armed.intensity(5, 1), 0);

    const refused = HaloScene.refused();
    expect(refused.intensity(5, 0), 0);
    expect(refused.intensity(0, 0), 1);
    expect(refused.intensity(0, 0.2), 0);
    expect(refused.intensity(23, 0.7), 1);
  });

  test('demo lights every other light at half', () {
    const demo = HaloScene.demo();
    expect(demo.intensity(0, 0), 0.5);
    expect(demo.intensity(1, 0), 0);
    expect(HaloScene.lights, 24);
  });

  test('flood, swell and response per scene', () {
    expect(const HaloScene.off().flood(0), 0);
    expect(const HaloScene.light().flood(0), 0.26);
    expect(const HaloScene.idle().flood(0), 0.07);
    expect(HaloScene.turn(angle: 0, distance: 0).flood(0), closeTo(0.2, 1e-9));
    expect(HaloScene.turn(angle: 0, distance: 300).flood(0), 0.08);
    expect(const HaloScene.offRoute(0).flood(0), 0.06);

    expect(const HaloScene.arrived().swellAt, 0.45);
    expect(const HaloScene.ignite().swellAt, 0.53);
    expect(const HaloScene.idle().swellAt, isNull);

    expect(const HaloScene.searching().response, 0.03);
    expect(const HaloScene.light(blinking: true).response, 0.02);
    expect(const HaloScene.light().response, 0.09);
    expect(const HaloScene.compass(0).response, 0.14);
    expect(const HaloScene.off().response, 0.11);
  });

  test('scenes compare by value', () {
    final turn = HaloScene.turn(angle: 10, distance: 0);
    const same = HaloScene(HaloKind.arc, hue: HaloHue.go, angle: 10, span: 11);
    expect(turn, same);
    expect(turn.hashCode, same.hashCode);
    expect(turn, isNot(HaloScene.turn(angle: 20, distance: 0)));
  });
}
