// The riding screen at the events of a ride: the wrong way, arrival, rain, and a halo out of reach.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/halo/halo_connection.dart' show HaloPhase;
import 'package:openhalo/nav/nav_phase.dart';
import 'package:openhalo/ui/core/halo/halo_scene.dart';
import 'package:openhalo/ui/core/theme/tokens.dart';
import 'package:openhalo/ui/features/ride/views/ride_screen.dart';
import 'package:openhalo/ui/features/ride/views/ride_summary_screen.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/harness.dart';
import 'support/nav_fakes.dart';
import 'support/ride_rig.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('riding a saved route backwards: turn around, or reverse the route', (tester) async {
    final log = haptics(tester);
    final route = NavRoute(
      points: [at(0, 0), at(1000, 0), at(1000, -800)],
      maneuvers: const [Maneuver(pointIndex: 1, angle: 90, text: 'Turn right')],
      destination: 'Lakeside loop',
    );
    final rig = await open(
      tester,
      start: (rig) async {
        unawaited(rig.nav.startGpx(route, from: GpxStart.fromHere));
        await tester.pump();
      },
    );
    for (final east in [0.0, 100.0, 200.0, 300.0, 250.0, 200.0, 160.0]) {
      await rig.fix(tester, east, 0);
    }
    log.clear();
    await rig.fix(tester, 120, 0);
    await rig.h.settle(tester);
    expect(find.text('You are following the route backwards'), findsOneWidget);
    expect(rich('Turn around'), findsOneWidget);
    expect(find.text('Reverse route'), findsOneWidget);
    expect(scene(tester), const HaloScene.wrongWay());
    expect(log, ['long']);
    await rig.h.shoot(tester, 'ride_wrong_way');

    await tester.tap(find.text('Reverse route'));
    await tester.pump();
    await rig.fix(tester, 80, 0);
    await rig.h.settle(tester);
    expect(Geo.distance(rig.nav.route!.points.first, at(1000, -800)), lessThan(1));
    expect(rich('Turn around'), findsNothing);
    expect(find.text('Straight on for'), findsOneWidget);
  });

  testWidgets('a route to a place cannot be reversed: ignore the warning or end the ride', (
    tester,
  ) async {
    final rig = await open(tester, start: (rig) => rig.rideTo(tester, place(1200, -1900)));
    for (final east in [0.0, 100.0, 200.0, 300.0, 250.0, 200.0, 160.0, 120.0]) {
      await rig.fix(tester, east, 0);
    }
    await rig.h.settle(tester);
    expect(rich('Turn around'), findsOneWidget);
    expect(find.text('Reverse route'), findsNothing);
    expect(find.text('End ride'), findsOneWidget);

    await tester.tap(find.text('Ignore'));
    await rig.h.settle(tester);
    expect(rig.nav.wrongWay, isFalse);
    expect(find.text('Straight on for'), findsOneWidget);
  });

  testWidgets('arriving fills the ring; Done shows the summary, and its Done goes Home', (
    tester,
  ) async {
    final log = haptics(tester);
    final rig = await open(
      tester,
      fromHome: true,
      start: (rig) => rig.rideTo(tester, place(2300, -2000)),
    );
    for (var east = 0.0; east <= 2300; east += 100) {
      await rig.fix(tester, east, 0, seconds: 24);
    }
    for (var south = 100.0; south < 2000; south += 100) {
      await rig.fix(tester, 2300, -south, seconds: 24);
    }
    await rig.h.settle(tester);
    log.clear();
    await rig.fix(tester, 2300, -2000, seconds: 24);
    await rig.h.settle(tester);
    expect(rig.nav.phase, NavPhase.arrived);
    expect(find.text('You have arrived at'), findsOneWidget);
    expect(rich('Arrived'), findsOneWidget);
    expect(find.text(market), findsOneWidget);
    expect(rich('4.3 km in 17 min'), findsOneWidget);
    expect(scene(tester), const HaloScene.arrived());
    expect(log, [
      'heavyImpact',
      'selectionClick',
      'selectionClick',
    ], reason: 'a heavy impact, two ticks');
    await rig.h.shoot(tester, 'ride_arrived');

    await tester.tap(find.text('Done'));
    await rig.h.settle(tester);
    expect(rig.nav.phase, NavPhase.summary);
    expect(find.byType(RideSummaryScreen), findsOneWidget);
    expect(rich('4.3'), findsOneWidget);
    expect(find.text('Thursday 17 December · 18:04 to 18:21'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await rig.h.settle(tester);
    expect(rig.nav.phase, NavPhase.idle);
    expect(find.byType(RideScreen), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('new rain shows in a banner and circles the ring for two laps', (tester) async {
    final rig = await open(
      tester,
      start: (rig) async {
        await rig.rideTo(tester, place(1200, -1900));
        await rig.forecastRain(tester);
      },
    );
    await rig.fix(tester, 0, 0);
    await rig.h.settle(tester);
    expect(rich('Rain in'), findsNothing);
    expect(scene(tester), HaloScene.turn(angle: 0, distance: 1200));

    unawaited(rig.alerts!.setRainEnabled(true).then((_) => rig.alerts!.checkRain()));
    await tester.pump();
    await rig.h.settle(tester, const Duration(milliseconds: 600));
    expect(rich('Rain in 15 min · light, about 15 min'), findsOneWidget);
    expect(scene(tester), const HaloScene.rain());
    expect(find.text('Straight on for'), findsOneWidget, reason: 'the turn stays on the screen');
    await rig.h.shoot(tester, 'ride_rain');

    await rig.h.settle(tester, const Duration(seconds: 2));
    expect(scene(tester), HaloScene.turn(angle: 0, distance: 1200));
    expect(rich('Rain in 15 min'), findsOneWidget);
    rig.dispose();
  });

  testWidgets('rain waits on the ring while a turn is under 100 m away', (tester) async {
    final rig = await open(
      tester,
      start: (rig) async {
        await rig.rideTo(tester, place(1200, -1900));
        await rig.forecastRain(tester);
      },
    );
    await rig.fix(tester, 0, 0);
    await rig.fix(tester, 1120, 0);
    unawaited(rig.alerts!.setRainEnabled(true).then((_) => rig.alerts!.checkRain()));
    await tester.pump();
    await rig.h.settle(tester, const Duration(milliseconds: 400));
    expect(rich('Rain in 15 min'), findsOneWidget);
    expect(scene(tester).hue, HaloHue.go);

    await rig.fix(tester, 1200, -100);
    await tester.pump(const Duration(milliseconds: 100));
    expect(scene(tester), const HaloScene.rain());
    await rig.h.settle(tester, const Duration(seconds: 3));
    expect(scene(tester).hue, HaloHue.go);
    rig.dispose();
  });

  testWidgets('with the halo out of reach the turns go on and a banner says so', (tester) async {
    final rig = await open(
      tester,
      connected: false,
      start: (rig) => rig.rideTo(tester, place(1200, -1660)),
    );
    expect(rig.h.halo.phase, HaloPhase.disconnected);
    await rig.fix(tester, 0, 0);
    await rig.fix(tester, 960, 0);
    await rig.h.settle(tester);
    expect(
      find.text('Halo out of reach. Reconnecting; your turns continue here on the phone.'),
      findsOneWidget,
    );
    expect(find.text('Turn right in'), findsOneWidget);
    expect(rich('240'), findsOneWidget);
    expect(rich('1.9 km left · 8 min'), findsOneWidget);
    expect(scene(tester), const HaloScene.off());
    await rig.h.shoot(tester, 'ride_lost');
  });
}
