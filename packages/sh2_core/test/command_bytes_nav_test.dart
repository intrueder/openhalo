import 'dart:typed_data';

import 'package:sh2_core/sh2_core.dart';
import 'package:test/test.dart';

/// The bytes of the navigation commands of service 1. A failure here means the device would
/// receive something different.
void main() {
  test('service 1, display: navigation', () {
    expect(Sh2Commands.navIntro('Home'), [1, 32, 2, 72, 111, 109, 101, 0]);
    expect(Sh2Commands.carouselPosition(3, 0x2fd), [1, 36, 3, 253, 2, 0, 0]);
    expect(Sh2Commands.navCard(distance: 250, angle: -90, text: 'Main St'), [
      1,
      35,
      0,
      253,
      2,
      0,
      0,
      0,
      0,
      0,
      250,
      255,
      166,
      0,
      0,
      220,
      77,
      97,
      105,
      110,
      32,
      83,
      116,
      0,
    ]);
    expect(
      Sh2Commands.navTurn(
        angle: 45,
        progress: 80,
        distance: 120,
        text: 'Elm',
        nextAngle: -135,
        nextProgress: 10,
        nextDistance: 300,
        returning: true,
        metric: false,
      ),
      [
        1,
        17,
        67,
        255,
        255,
        0,
        45,
        208,
        67,
        255,
        255,
        255,
        121,
        10,
        128,
        0,
        1,
        138,
        128,
        0,
        3,
        216,
        69,
        108,
        109,
        0,
      ],
    );
    expect(Sh2Commands.navDestination(progress: 90, distance: 40, text: 'Café'), [
      1,
      1,
      67,
      255,
      255,
      0,
      90,
      0,
      0,
      0,
      40,
      67,
      97,
      102,
      233,
      0,
    ]);
    expect(Sh2Commands.navPointer(angle: 200, distance: 75, text: 'Back'), [
      1,
      22,
      30,
      255,
      255,
      0,
      200,
      0,
      0,
      0,
      75,
      66,
      97,
      99,
      107,
      0,
    ]);
    expect(Sh2Commands.navPointerStandby(distance: 10, text: 'Wait', metric: false), [
      1,
      24,
      30,
      255,
      255,
      128,
      0,
      0,
      33,
      87,
      97,
      105,
      116,
      0,
    ]);
    expect(Sh2Commands.navTurnAround(distance: -5, text: 'U'), [
      1,
      1,
      253,
      237,
      255,
      8,
      0,
      0,
      0,
      0,
      0,
      85,
      0,
    ]);
    expect(Sh2Commands.navReroute(), [1, 2]);
    expect(Sh2Commands.navPointerOff(), [1, 23]);
    expect(Sh2Commands.navOff(), [1, 3]);
  });
}
