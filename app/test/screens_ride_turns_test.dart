// The riding screen on the way: waiting for GPS, going straight, turns, and leaving the route.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/nav/nav_phase.dart';
import 'package:openhalo/ui/core/halo/halo_scene.dart';
import 'package:openhalo/ui/features/ride/views/ride_screen.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/harness.dart';
import 'support/nav_fakes.dart';
import 'support/ride_rig.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets(
    'before the first position it waits for GPS; going back ends the ride and returns Home',
    (tester) async {
      final rig = await open(
        tester,
        fromHome: true,
        start: (rig) => rig.rideTo(tester, place(2300, -1900)),
      );
      expect(find.text('Waiting for GPS'), findsOneWidget);
      expect(rich('Finding you'), findsOneWidget);
      expect(find.text('Stay in the open for a moment'), findsOneWidget);
      expect(rich('4.2 km left'), findsOneWidget);
      expect(scene(tester), const HaloScene.searching());
      await rig.h.shoot(tester, 'ride_gps');

      await tester.binding.handlePopRoute();
      await rig.h.settle(tester);
      expect(rig.nav.phase, NavPhase.idle);
      expect(find.byType(RideScreen), findsNothing);
      expect(find.text('Home'), findsOneWidget);
    },
  );

  for (final light in [false, true]) {
    testWidgets('far from a turn it says how long to go straight${light ? ', light theme' : ''}', (
      tester,
    ) async {
      final rig = await open(
        tester,
        light: light,
        start: (rig) => rig.rideTo(tester, place(1200, -1900)),
      );
      await rig.fix(tester, 0, 0);
      await rig.h.settle(tester);
      expect(find.text('Straight on for'), findsOneWidget);
      expect(rich('1.2'), findsOneWidget);
      expect(find.text('then Rue Rachel Est'), findsOneWidget);
      expect(rich('3.1 km left · 12 min'), findsOneWidget);
      expect(scene(tester), HaloScene.turn(angle: 0, distance: 1200));
      await rig.h.shoot(tester, light ? 'ride_on_route_light' : 'ride_on_route');
    });
  }

  testWidgets('near a turn it names it, grows the arc and vibrates at 100 m and 20 m', (
    tester,
  ) async {
    final log = haptics(tester);
    final rig = await open(tester, start: (rig) => rig.rideTo(tester, place(1200, -1900)));
    await rig.fix(tester, 0, 0);
    expect(log, isEmpty);
    await rig.fix(tester, 1120, 0);
    await rig.h.settle(tester);
    expect(find.text('Turn right in'), findsOneWidget);
    expect(rich('80'), findsOneWidget);
    expect(find.text('Rue Rachel Est'), findsOneWidget);
    expect(rich('2.0 km left · 8 min'), findsOneWidget);
    final ring = scene(tester);
    expect(ring.angle, 90);
    expect(ring.span, closeTo(3 + 8 * (1 - 80 / 300), 0.01));
    expect(log, ['heavyImpact', 'heavyImpact'], reason: 'right is two short pulses');
    await rig.h.shoot(tester, 'ride_approach');

    await rig.fix(tester, 1150, 0);
    await rig.h.settle(tester);
    expect(log, hasLength(2), reason: 'once per threshold');
    await rig.fix(tester, 1185, 0);
    await rig.h.settle(tester);
    expect(log, hasLength(4));
  });

  testWidgets('a left turn is one long pulse, and none with the setting off', (tester) async {
    final log = haptics(tester);
    final route = NavRoute(
      points: [at(0, 0), at(600, 0), at(600, 800), at(1400, 800)],
      maneuvers: const [
        Maneuver(pointIndex: 1, angle: -90, text: 'Turn left'),
        Maneuver(pointIndex: 2, angle: 90, text: 'Turn right'),
      ],
      destination: 'Canal loop',
    );
    final rig = await open(
      tester,
      start: (rig) async {
        unawaited(rig.nav.startGpx(route, from: GpxStart.fromHere));
        await tester.pump();
      },
    );
    await rig.fix(tester, 0, 0);
    await rig.fix(tester, 510, 0);
    await rig.h.settle(tester);
    expect(find.text('Turn left in'), findsOneWidget);
    expect(
      find.text('Turn left'),
      findsNothing,
      reason: 'a turn without a street name is not said twice',
    );
    expect(scene(tester).angle, 270);
    expect(log, ['long']);

    log.clear();
    await rig.h.settings.setBool('turnVibration', false);
    await rig.fix(tester, 600, 400);
    await rig.fix(tester, 600, 720);
    await rig.h.settle(tester);
    expect(find.text('Turn right in'), findsOneWidget);
    expect(log, isEmpty);
  });

  testWidgets('off the route it points back, then looks for a new route', (tester) async {
    final log = haptics(tester);
    final rig = await open(tester, start: (rig) => rig.rideTo(tester, place(1200, -1900)));
    await rig.fix(tester, 500, 0);
    await rig.fix(tester, 600, 0);
    await rig.fix(tester, 560, 40);
    log.clear();
    await rig.fix(tester, 520, 80);
    await rig.fix(tester, 480, 120);
    await rig.h.settle(tester);
    expect(find.text('Off route. Head this way for'), findsOneWidget);
    expect(rich('120'), findsOneWidget);
    expect(find.text('back to the route'), findsOneWidget);
    expect(scene(tester), const HaloScene.offRoute(225));
    expect(log, ['heavyImpact', 'heavyImpact', 'heavyImpact'], reason: 'three short pulses');
    await rig.h.shoot(tester, 'ride_off_route');

    rig.routing.hold = Completer();
    await rig.fix(tester, 440, 160);
    await rig.fix(tester, 400, 200);
    await rig.fix(tester, 360, 240);
    await rig.h.settle(tester);
    expect(rig.nav.rerouting, isTrue);
    expect(find.text('Keep riding'), findsOneWidget);
    expect(rich('New route'), findsOneWidget);
    expect(find.text('Ready in a few seconds'), findsOneWidget);
    expect(scene(tester), const HaloScene.searching());
    await rig.h.shoot(tester, 'ride_reroute');

    rig.routing.hold!.complete();
    await tester.pump();
    await rig.fix(tester, 360, 240);
    await rig.h.settle(tester);
    expect(find.text('Straight on for'), findsOneWidget);
    expect(rich('840'), findsOneWidget);
  });
}
