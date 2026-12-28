// A ride on a route and a ride by compass: what reaches the device, arrival and reroutes.

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/nav/data/location.dart';
import 'package:openhalo/nav/models/place.dart';
import 'package:openhalo/nav/models/riding_style.dart';
import 'package:openhalo/nav/nav_phase.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/nav_fakes.dart';
import 'support/nav_rig.dart';

void main() {
  useNavController();

  group('a ride on a route', () {
    test('sends the intro, the turn, the destination and the arrival to the device', () async {
      await nav.choose(bakery);
      var mark = halo.sent.length;
      await nav.startRide();
      expect(nav.phase, NavPhase.riding);
      expect(nav.kind, RideKind.route);
      expect(nav.waitingForGps, isTrue);
      expect(halo.since(mark), [(1, 32), (1, 36)]);
      expect(recents.places.single.name, 'Bakery');

      mark = halo.sent.length;
      await fix(100, 0);
      expect(nav.waitingForGps, isFalse);
      expect(halo.since(mark), isEmpty);
      expect(nav.latest!.next!.text, 'Mill Lane');
      expect(nav.remaining, closeTo(700, 2));
      expect(nav.remainingTime!.inSeconds, closeTo(210, 1));

      await fix(450, 0);
      expect(halo.since(mark), [(2, 0), (1, 17)]);
      expect(nav.metrics.distance, closeTo(350, 2), reason: 'measured from the first position');

      mark = halo.sent.length;
      await fix(500, -60);
      await fix(500, -230);
      expect(halo.since(mark), [(1, 3), (1, 1)]);

      mark = halo.sent.length;
      await fix(500, -290);
      expect(nav.phase, NavPhase.arrived);
      expect(halo.since(mark), [(1, 23), (1, 3), (2, 0), (1, 1)]);
      expect(nav.summary!.title, 'Bakery');
      expect(nav.summary!.kind, RideKind.route);
      expect(nav.summary!.metrics.distance, closeTo(658, 5));

      await nav.stop();
      expect(nav.phase, NavPhase.summary);
      expect(nav.summary, isNotNull);
      nav.clear();
      expect(nav.phase, NavPhase.idle);
      expect(nav.summary, isNull);
    });

    test('a while after arrival the display is cleared; the arrival stays on the phone', () async {
      nav.dispose();
      nav = create(arrivalHold: const Duration(milliseconds: 30));
      await startTo(bakery);
      // The mark is taken before the arrival: taken after it, a slow run could find the clear
      // already sent. The arrival's own commands come first, the clear after them.
      final mark = halo.sent.length;
      await fix(500, -290);
      expect(nav.phase, NavPhase.arrived);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(halo.since(mark), [(1, 23), (1, 3), (2, 0), (1, 1), (1, 23), (1, 3)]);
      expect(nav.phase, NavPhase.arrived);
      final cleared = halo.sent.length;
      await nav.stop();
      expect(halo.sent.length, cleared, reason: 'the device is cleared once');
    });

    test(
      'riding away from the route computes a new one, with the search shown on the device',
      () async {
        await nav.setStyle(RidingStyle.road);
        await startTo(bakery);
        expect(routing.requests.length, 1);
        final mark = halo.sent.length;
        for (var i = 1; i <= 8; i++) {
          await fix(100, 20.0 * i);
        }
        expect(routing.requests.length, 2);
        expect(routing.styles.last, RidingStyle.road);
        expect(Geo.distance(routing.requests.last, at(100, 140)), lessThan(25));
        expect(
          halo.since(mark),
          containsAllInOrder([(1, 22), (1, 2), (1, 23), (1, 3), (1, 32), (1, 36)]),
        );
        expect(nav.phase, NavPhase.riding);
        expect(nav.rerouting, isFalse);
        // On the new route the rider is on track again.
        await fix(110, 160);
        expect(nav.latest!.status, GuidanceStatus.onRoute);
      },
    );

    test('a failed reroute keeps guiding on the old route', () async {
      await startTo(bakery);
      routing.offline = true;
      final mark = halo.sent.length;
      for (var i = 1; i <= 8; i++) {
        await fix(100, 20.0 * i);
      }
      expect(nav.phase, NavPhase.riding);
      expect(nav.latest!.status, GuidanceStatus.offRoute);
      expect(nav.rerouting, isFalse);
      // The search animation was cleared and the pointer is back.
      final sent = halo.since(mark);
      expect(sent.sublist(sent.indexOf((1, 2))), [(1, 2), (1, 23), (1, 3), (1, 22)]);
    });

    test('ending a ride clears the device and shows its summary', () async {
      await startTo(bakery);
      await fix(100, 0);
      await fix(450, 0);
      final mark = halo.sent.length;
      await nav.stop();
      expect(nav.phase, NavPhase.summary);
      expect(nav.summary!.metrics.distance, closeTo(350, 2));
      expect(halo.since(mark), [(1, 23), (1, 3), (1, 36)]);
      await fix(460, 0);
      expect(halo.sent.length, mark + 3, reason: 'no guidance after the end');
    });

    test('a ride of a few metres has no summary', () async {
      await startTo(bakery);
      await fix(20, 0);
      await nav.stop();
      expect(nav.phase, NavPhase.idle);
      expect(nav.summary, isNull);
    });

    test(
      'without a connected SmartHalo the phone still guides, and a late one gets the intro',
      () async {
        halo.setReady(false);
        await startTo(bakery);
        await fix(450, 0);
        expect(nav.latest!.next!.text, 'Mill Lane');
        expect(halo.sent, isEmpty);
        halo.setReady(true);
        await pumpEventQueue();
        expect(halo.since(0), [(1, 32), (1, 36)]);
      },
    );

    test('imperial units reach the device, also when changed during the ride', () async {
      await startTo(bakery);
      await fix(450, 0);
      expect(halo.sent.last[14] & 0x80, 0);
      await settings.setMetric(false);
      await fix(460, 0);
      final turn = halo.sent.last;
      expect((turn[0], turn[1]), (1, 17));
      expect(turn[14] & 0x80, 0x80, reason: 'bit 31 of the distance marks feet');
    });

    test('the position stream failing ends the ride with the reason', () async {
      await startTo(bakery);
      location.fixes.addError(LocationException('Location is turned off on this phone.'));
      await pumpEventQueue();
      expect(nav.phase, NavPhase.idle);
      expect(nav.error, contains('turned off'));
    });
  });

  group('compass mode', () {
    test('points at the place, then arrives', () async {
      routing.offline = true;
      var mark = halo.sent.length;
      await nav.startCompass(Place(name: 'Market', detail: '', position: at(0, 600)));
      expect(nav.phase, NavPhase.riding);
      expect(halo.since(mark), [(1, 32), (1, 36)]);
      expect(recents.places.single.name, 'Market');
      expect(nav.route, isNull);

      mark = halo.sent.length;
      await fix(0, 0);
      expect(halo.since(mark), [(1, 24)]);
      expect(nav.compass!.pointerAngle, isNull);
      await fix(20, 0);
      await fix(40, 0);
      await fix(60, 0);
      expect(halo.sent.last.sublist(0, 5), [1, 22, 0, 0, 255]);
      expect(nav.compass!.pointerAngle, closeTo(-96, 3));
      expect(nav.remaining, closeTo(603, 2));
      expect(nav.remainingTime, isNotNull);
      expect(nav.navigationCard()!.sublist(0, 3), [1, 35, 0]);

      mark = halo.sent.length;
      await fix(10, 580);
      expect(nav.phase, NavPhase.arrived);
      expect(halo.since(mark), [(1, 23), (1, 3), (2, 0), (1, 1)]);
      expect(nav.summary!.kind, RideKind.compass);
    });
  });
}
