import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/nav/data/daily_goal.dart';
import 'package:openhalo/nav/data/recents.dart';
import 'package:openhalo/nav/models/place.dart';
import 'package:sh2_core/sh2_core.dart';

RideSummary rideOf(double metres, DateTime end, {int minutes = 10}) => RideSummary(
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
  group('daily goal', () {
    late MemoryStore store;
    late DailyGoal goal;
    late DateTime now;
    late int reached;

    DailyGoal create() => DailyGoal(store, clock: () => now)..reached.listen((_) => reached++);

    setUp(() {
      now = DateTime(2026, 12, 17, 8);
      reached = 0;
      store = MemoryStore();
      goal = create();
    });

    test('is off at first, at 20 km', () {
      expect(goal.enabled, isFalse);
      expect(goal.kind, GoalKind.distance);
      expect(goal.metres, 20000);
      expect(goal.progress, 0);
    });

    test(
      'progress is today\'s rides plus the one under way; reaching it fires once a day',
      () async {
        await goal.setEnabled(true);
        await goal.setMetres(10000);
        await goal.addRide(rideOf(4000, now));
        expect(goal.today.metres, 4000);
        expect(goal.percent, 40);

        goal.setLive(const RideMetrics(distance: 5000, moving: Duration(minutes: 15)));
        expect(goal.today.metres, 9000);
        expect(goal.today.seconds, 25 * 60);
        await pumpEventQueue();
        expect(reached, 0);
        goal.setLive(const RideMetrics(distance: 6100));
        goal.setLive(const RideMetrics(distance: 6200));
        await pumpEventQueue();
        expect(reached, 1);
        expect(goal.percent, 100);
        await goal.addRide(rideOf(6200, now));
        expect(goal.today.metres, 10200, reason: 'the live ride is replaced, not added twice');
        await pumpEventQueue();
        expect(reached, 1);

        // The same day after a restart: still reached, no second signal.
        goal = create();
        expect(goal.today.metres, 10200);
        goal.setLive(const RideMetrics(distance: 100));
        await pumpEventQueue();
        expect(reached, 1);

        // The next day starts at zero and can be reached again.
        now = DateTime(2026, 12, 18, 9);
        expect(goal.today.metres, 100, reason: 'only the ride under way');
        goal.discardLive();
        expect(goal.percent, 0);
        await goal.addRide(rideOf(12000, now));
        await pumpEventQueue();
        expect(reached, 2);
      },
    );

    test('a goal that is off counts rides but never fires', () async {
      await goal.addRide(rideOf(50000, now));
      await pumpEventQueue();
      expect(reached, 0);
      expect(goal.progress, 0);
      expect(goal.today.metres, 50000);
      // Turned on with the distance already ridden: reached at once.
      await goal.setEnabled(true);
      await pumpEventQueue();
      expect(reached, 1);
    });

    test('a time goal counts the time spent moving', () async {
      await goal.setEnabled(true);
      await goal.setKind(GoalKind.time);
      await goal.setTime(const Duration(minutes: 40));
      await goal.addRide(rideOf(3000, now, minutes: 10));
      expect(goal.percent, 25);
      await goal.setTime(const Duration(minutes: 1));
      expect(goal.time, const Duration(minutes: 5), reason: 'limits');
      await goal.setMetres(10);
      expect(goal.metres, 1000);
    });

    test('the week lists seven days ending today, and old days are dropped', () async {
      await goal.setEnabled(true);
      await goal.setMetres(10000);
      await goal.addRide(rideOf(2500, DateTime(2026, 11, 1, 9)));
      await goal.addRide(rideOf(5000, DateTime(2026, 12, 15, 9)));
      await goal.addRide(rideOf(20000, DateTime(2026, 12, 17, 7)));
      final week = goal.week;
      expect(week.length, 7);
      expect(week.first.day, DateTime(2026, 12, 11));
      expect(week.last.day, DateTime(2026, 12, 17));
      expect([for (final d in week) d.progress], [0, 0, 0, 0, 0.5, 0, 1]);
      expect(goal.totalOn(DateTime(2026, 11, 1)).metres, 0, reason: 'older than five weeks');
      expect(create().week[4].total.metres, 5000);
    });
  });

  group('recents', () {
    Place place(String name, double lat) =>
        Place(name: name, detail: 'Bern', position: GeoPoint(lat, 7));

    test('keeps the last 8, most recent first, without doubles, across launches', () async {
      final store = MemoryStore();
      var recents = Recents(store);
      expect(recents.places, isEmpty);
      for (var i = 0; i < 10; i++) {
        await recents.add(place('Place $i', 46 + i / 100));
      }
      expect(recents.places.length, 8);
      expect(recents.places.first.name, 'Place 9');
      expect(recents.places.last.name, 'Place 2');

      await recents.add(place('Place 5', 46.05));
      expect(recents.places.length, 8);
      expect(recents.places.map((p) => p.name).take(2), ['Place 5', 'Place 9']);
      expect(recents.places.where((p) => p.name == 'Place 5').length, 1);

      recents = Recents(store);
      expect(recents.places.first.name, 'Place 5');
      expect(recents.places.first.position.latitude, 46.05);
      await recents.remove(place('Place 5', 46.05));
      expect(recents.places.first.name, 'Place 9');
      await recents.clear();
      expect(Recents(store).places, isEmpty);
    });

    test('an unreadable list is an empty one', () {
      final store = MemoryStore()..values['nav.recents'] = '{broken';
      expect(Recents(store).places, isEmpty);
    });
  });
}
