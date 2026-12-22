// Recording rides: the summary, saving it, the daily goal and the carousel mask.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/nav/data/card_settings.dart';
import 'package:openhalo/nav/data/daily_goal.dart';
import 'package:openhalo/nav/data/ride_store.dart';
import 'package:openhalo/nav/nav_phase.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/nav_rig.dart';

void main() {
  useNavController();

  group('recording', () {
    test('a free ride is measured, saved and counted towards the goal', () async {
      final directory = await Directory.systemTemp.createTemp('rides');
      addTearDown(() => directory.delete(recursive: true));
      final rides = RideStore(directory);
      final goal = DailyGoal(store, clock: () => now);
      await goal.setEnabled(true);
      await goal.setMetres(1000);
      var reached = 0;
      goal.reached.listen((_) => reached++);
      nav.dispose();
      nav = create(rides: rides, goal: goal);

      final mark = halo.sent.length;
      await nav.startFreeRide();
      expect(nav.kind, RideKind.free);
      expect(nav.title, 'Free ride');
      expect(nav.remaining, isNull);
      expect(nav.navigationCard(), isNull);
      for (var x = 0.0; x <= 600; x += 25) {
        await fix(x, 0);
      }
      expect(halo.since(mark).toSet(), {(1, 17)}, reason: 'a straight turn keeps the screen on');
      expect(nav.metrics.distance, closeTo(600, 2));
      expect(nav.metrics.averageSpeed, closeTo(5, 0.1));
      expect(nav.trace.length, greaterThan(20));
      expect(goal.today.metres, closeTo(600, 2));
      expect(goal.percent, inInclusiveRange(59, 60));

      await nav.stop();
      expect(nav.phase, NavPhase.summary);
      expect(rides.rides.single.title, 'Free ride');
      expect(goal.today.metres, closeTo(600, 2), reason: 'counted once');
      final reloaded = RideStore(directory);
      await reloaded.load();
      expect(reloaded.rides.single.metrics.distance, closeTo(600, 2));

      nav.clear();
      await nav.startFreeRide();
      for (var x = 600.0; x <= 1100; x += 25) {
        await fix(x, 0);
      }
      await pumpEventQueue();
      expect(reached, 1);
      await nav.stop();
      expect(rides.rides.length, 2);
      expect(goal.today.metres, closeTo(1100, 5));
    });

    test('a ride that fails to save after the screen closed tells nobody', () async {
      final directory = await Directory.systemTemp.createTemp('rides');
      addTearDown(() => directory.delete(recursive: true));
      nav.dispose();
      nav = create(rides: _FailingRides(directory));
      await startTo(bakery);
      for (var x = 0.0; x <= 200; x += 25) {
        await fix(x, 0);
      }
      // The ride ends while the device is still being cleared, and the controller goes away.
      halo.gate = Completer<void>();
      final stopping = nav.stop();
      await pumpEventQueue();
      nav.dispose();
      halo.gate!.complete();
      await stopping;
      expect(nav.error, contains('could not be saved'));
      nav = create();
    });

    test('the carousel mask of a ride is the rider\'s cards plus navigation', () async {
      final cards = CardSettings(store);
      await cards.setEnabled(HaloCard.navigation, false);
      await cards.setEnabled(HaloCard.goal, true);
      nav.dispose();
      nav = create(cards: cards);
      expect(nav.cardMask, cards.mask);
      await startTo(bakery);
      expect(nav.cardMask, cards.mask | 1);
      final position = halo.sent.last;
      expect(position.sublist(0, 3), [1, 36, 0]);
      expect(position[3] | position[4] << 8, cards.mask | 1);
    });
  });
}

/// A phone that cannot store rides.
class _FailingRides extends RideStore {
  _FailingRides(super.directory);
  @override
  Future<void> save(RideSummary ride) async => throw const FileSystemException('disk full');
}
