// The riding screen without a route (compass and free rides), the summary, and large text.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/nav/nav_phase.dart';
import 'package:openhalo/ui/core/halo/halo_scene.dart';
import 'package:openhalo/ui/features/ride/views/ride_summary_screen.dart';

import 'support/harness.dart';
import 'support/ride_rig.dart';

void main() {
  setUpAll(loadAppFonts);

  for (final light in [false, true]) {
    testWidgets('compass mode points at the place${light ? ', light theme' : ''}', (tester) async {
      final rig = await open(
        tester,
        light: light,
        fromHome: true,
        start: (rig) async {
          unawaited(rig.nav.startCompass(place(1697, 1697)));
          await tester.pump();
        },
      );
      expect(rich('Finding you'), findsOneWidget);
      await rig.fix(tester, 0, -20, seconds: 4);
      await rig.fix(tester, 0, -10, seconds: 4);
      await rig.fix(tester, 0, 0, seconds: 4);
      await rig.h.settle(tester);
      expect(find.text('COMPASS · NO ROUTE'), findsOneWidget);
      expect(rich('2.4'), findsOneWidget);
      expect(find.text('IN A STRAIGHT LINE'), findsOneWidget);
      expect(find.text(market), findsOneWidget);
      expect(rich('North-east · 45°'), findsOneWidget);
      expect(scene(tester), const HaloScene.compass(45));
      await rig.h.shoot(tester, light ? 'ride_compass_light' : 'ride_compass');
      if (light) return;

      // Twenty metres are not worth a summary: ending goes straight Home.
      await tester.tap(find.text('End'));
      await rig.h.settle(tester);
      expect(rig.nav.phase, NavPhase.idle);
      expect(find.text('Home'), findsOneWidget);
    });
  }

  testWidgets('a free ride counts the distance; ending it shows the summary, which can be shared', (
    tester,
  ) async {
    final shared = <RideShare>[];
    final rig = await open(
      tester,
      share: (share) async => shared.add(share),
      start: (rig) async {
        unawaited(rig.nav.startFreeRide());
        await tester.pump();
      },
    );
    for (var east = 0.0; east <= 2400; east += 60) {
      await rig.fix(tester, east, east * 0.4);
    }
    await rig.h.settle(tester);
    expect(find.text('FREE RIDE · NO ROUTE'), findsOneWidget);
    expect(rich('2.6'), findsOneWidget);
    expect(find.text('RIDDEN'), findsOneWidget);
    expect(find.text('Speed'), findsOneWidget);
    expect(rich('6:40 riding'), findsOneWidget);
    expect(scene(tester), const HaloScene.idle());
    await rig.h.shoot(tester, 'ride_free');

    await tester.tap(find.text('End ride'));
    await rig.h.settle(tester);
    expect(rig.nav.phase, NavPhase.summary);
    expect(find.text('Free ride'), findsOneWidget);
    expect(find.text('Riding time'), findsOneWidget);
    expect(rich('6:40'), findsOneWidget);

    await tester.tap(find.text('Share'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(shared, hasLength(1));
    expect(shared.single.text, startsWith('Free ride: 2.6 km in 6:40'));
  });

  for (final light in [false, true]) {
    testWidgets('the summary of a sample ride${light ? ', light theme' : ''}', (tester) async {
      final h = Harness.paired();
      addTearDown(h.dispose);
      await h.show(
        tester,
        RideSummaryScreen(ride: sampleRide(), onDone: () {}, share: (_) async {}),
        light: light,
      );
      expect(find.text(market), findsOneWidget);
      expect(find.text('Thursday 17 December · 18:04 to 18:42'), findsOneWidget);
      expect(rich('12.4'), findsOneWidget);
      for (final text in ['38:12', '19.5 km/h', '34.2 km/h', '96 m']) {
        expect(find.text(text, findRichText: true), findsOneWidget, reason: text);
      }
      for (final name in ['Riding time', 'Average speed', 'Top speed', 'Climb']) {
        expect(find.text(name), findsOneWidget);
      }
      await h.shoot(tester, light ? 'ride_summary_light' : 'ride_summary');

      if (light) return;
      await h.settings.setMetric(false);
      await h.settings.setIs24h(false);
      await h.settle(tester, const Duration(milliseconds: 200));
      expect(rich('7.7'), findsOneWidget);
      expect(find.text('Thursday 17 December · 6:04 pm to 6:42 pm'), findsOneWidget);
    });
  }

  testWidgets('nothing overflows at twice the text size on a small phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final rig = await open(tester, start: (rig) => rig.rideTo(tester, place(1200, -1900)));
    tester.view.physicalSize = const Size(640, 1136);
    await rig.fix(tester, 0, 0);
    await rig.fix(tester, 1120, 0);
    await rig.h.settle(tester);
    expect(find.text('Turn right in'), findsOneWidget);
    for (final east in [1000.0, 900.0, 800.0, 700.0]) {
      await rig.fix(tester, east, 0);
    }
    await rig.h.settle(tester);
    expect(rich('Turn around'), findsOneWidget);
    unawaited(rig.nav.stop());
    await rig.h.settle(tester);
    expect(find.byType(RideSummaryScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
