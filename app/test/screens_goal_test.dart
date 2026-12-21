// The daily goal screen on a week of rides.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/nav/data/daily_goal.dart';
import 'package:openhalo/ui/core/halo/halo_scene.dart';
import 'package:openhalo/ui/core/halo/halo_widgets.dart';
import 'package:openhalo/ui/features/goal/views/daily_goal_screen.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/harness.dart';

RideSummary _ride(double metres, DateTime end, {int minutes = 10}) => RideSummary(
  title: 'Free ride',
  kind: RideKind.free,
  start: end.subtract(Duration(minutes: minutes)),
  end: end,
  metrics: RideMetrics(
    distance: metres,
    moving: Duration(minutes: minutes),
    elapsed: Duration(minutes: minutes),
  ),
  trace: const [],
);

void main() {
  setUpAll(loadAppFonts);

  Finder rich(String text) => find.textContaining(text, findRichText: true);
  HaloScene scene(WidgetTester tester) => tester.widget<HaloSlot>(find.byType(HaloSlot)).scene;

  /// Thursday 17 December 2026, with a sample week: Monday full, Tuesday about half,
  /// nothing on Wednesday, 12.4 km so far today.
  Future<(Harness, DailyGoal)> open(WidgetTester tester, {bool light = false}) async {
    final h = Harness.paired();
    final goal = DailyGoal(MemoryStore(), clock: () => DateTime(2026, 12, 17, 18));
    addTearDown(() {
      goal.dispose();
      h.dispose();
    });
    unawaited(goal.setEnabled(true));
    unawaited(goal.addRide(_ride(21000, DateTime(2026, 12, 14, 9), minutes: 62)));
    unawaited(goal.addRide(_ride(9000, DateTime(2026, 12, 15, 9), minutes: 27)));
    unawaited(goal.addRide(_ride(12400, DateTime(2026, 12, 17, 9), minutes: 38)));
    await tester.pump();
    h.goal = goal;
    await h.show(tester, const DailyGoalScreen(), light: light);
    return (h, goal);
  }

  Future<void> tap(WidgetTester tester, Harness h, Finder target) async {
    await tester.tap(target);
    await h.settle(tester, const Duration(milliseconds: 300));
  }

  for (final light in [false, true]) {
    testWidgets('today in the ring, the week under it${light ? ', light theme' : ''}', (
      tester,
    ) async {
      final (h, goal) = await open(tester, light: light);
      expect(find.text('Daily goal'), findsOneWidget);
      expect(rich('12.4 km'), findsOneWidget);
      expect(find.text('OF 20 KM TODAY'), findsOneWidget);
      expect(rich('20 km a day'), findsOneWidget);
      expect(scene(tester), HaloScene.progress(goal.progress));
      expect(goal.progress, closeTo(0.62, 0.001));
      final week = tester
          .widgetList<StaticHalo>(find.byType(StaticHalo))
          .map((halo) => halo.scene.progress);
      expect(week, [1, 0.45, 0, 0.62, 0, 0, 0]);
      expect(
        find.bySemanticsLabel(
          'This week: Monday full, Tuesday 45 percent, Wednesday none, Thursday 62 percent',
        ),
        findsOneWidget,
      );
      await h.shoot(tester, light ? 'goal_daily_light' : 'goal_daily');
    });
  }

  testWidgets('the goal steps by one up to 20 and by five beyond, in the rider\'s units', (
    tester,
  ) async {
    final (h, goal) = await open(tester);
    await tap(tester, h, find.bySemanticsLabel('Raise the goal'));
    expect(goal.metres, 25000);
    expect(rich('25 km a day'), findsOneWidget);
    expect(find.text('OF 25 KM TODAY'), findsOneWidget);
    await tap(tester, h, find.bySemanticsLabel('Lower the goal'));
    await tap(tester, h, find.bySemanticsLabel('Lower the goal'));
    expect(goal.metres, 19000);

    await h.settings.setMetric(false);
    await h.settle(tester, const Duration(milliseconds: 200));
    expect(rich('11.8 mi a day'), findsOneWidget);
    expect(rich('7.7 mi'), findsOneWidget);
    await tap(tester, h, find.bySemanticsLabel('Raise the goal'));
    expect(goal.metres, closeTo(12 * 1609.344, 0.01));
    expect(rich('12 mi a day'), findsOneWidget);
  });

  testWidgets('a goal in riding time', (tester) async {
    final (h, goal) = await open(tester);
    await tap(tester, h, find.text('Time'));
    expect(goal.kind, GoalKind.time);
    expect(rich('38 min'), findsOneWidget);
    expect(find.text('OF 1 H 00 TODAY'), findsOneWidget);
    expect(rich('1 h 00 a day'), findsOneWidget);
    await h.shoot(tester, 'goal_time');

    await tap(tester, h, find.bySemanticsLabel('Lower the goal'));
    expect(goal.time, const Duration(minutes: 55));
    expect(rich('55 min a day'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tap(tester, h, find.bySemanticsLabel('Raise the goal'));
    }
    expect(goal.time, const Duration(minutes: 90));
    expect(rich('1 h 30 a day'), findsOneWidget);
  });

  testWidgets('the switch turns the goal off, and reaching the goal swells the ring once', (
    tester,
  ) async {
    final (h, goal) = await open(tester);
    await tap(tester, h, find.text('Fill the ring on the device'));
    expect(goal.enabled, isFalse);
    expect(scene(tester), const HaloScene.progress(0));
    await tap(tester, h, find.text('Fill the ring on the device'));
    expect(goal.enabled, isTrue);

    for (var i = 0; i < 8; i++) {
      await tap(tester, h, find.bySemanticsLabel('Lower the goal'));
    }
    expect(goal.metres, 12000);
    expect(scene(tester), const HaloScene.arrived());
    await h.settle(tester, const Duration(seconds: 2));
    expect(scene(tester), const HaloScene.progress(1));
  });

  testWidgets('nothing overflows at twice the text size on a small phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final (h, _) = await open(tester);
    tester.view.physicalSize = const Size(640, 1136);
    await h.settle(tester);
    expect(find.text('Daily goal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
