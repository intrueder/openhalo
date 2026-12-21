// Riding a saved route: the lead-in to its start and riding it backwards.

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/nav/nav_controller.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/nav_fakes.dart';
import 'support/nav_rig.dart';

void main() {
  useNavController();

  group('a saved route', () {
    // 1 km east along y = 500, starting at x = 0.
    NavRoute saved() =>
        routeFromLine([at(0, 500), at(500, 500), at(1000, 500)], destination: 'Canal loop');

    test('ride to the start: a route leads there, then the saved one takes over', () async {
      var mark = halo.sent.length;
      await nav.startGpx(saved());
      expect(nav.phase, NavPhase.riding);
      expect(nav.kind, RideKind.gpx);
      expect(nav.title, 'Canal loop');
      expect(nav.toStart, isTrue);
      expect(nav.route!.destination, 'Start of Canal loop');
      expect(nav.upcomingRoute!.destination, 'Canal loop');
      expect(nav.canReverse, isFalse);
      expect(halo.since(mark), [(1, 32), (1, 36)]);

      await fix(0, 200);
      expect(nav.toStart, isTrue);
      mark = halo.sent.length;
      await fix(0, 480);
      expect(nav.toStart, isFalse);
      expect(nav.route!.destination, 'Canal loop');
      expect(halo.since(mark).sublist(0, 4), [(1, 23), (1, 3), (1, 32), (1, 36)]);
      expect(nav.canReverse, isTrue);
      await fix(100, 500);
      expect(nav.latest!.status, GuidanceStatus.onRoute);
      expect(nav.remaining, closeTo(900, 2));
    });

    test('ride to the start without network: the compass leads there', () async {
      routing.offline = true;
      await nav.startGpx(saved());
      expect(nav.phase, NavPhase.riding);
      expect(nav.toStart, isTrue);
      expect(nav.route, isNull);
      await fix(0, 100);
      expect(nav.compass!.distance, closeTo(400, 2));
      expect(nav.remaining, closeTo(400, 2));
      await fix(0, 480);
      expect(nav.toStart, isFalse);
      expect(nav.compass, isNull);
      expect(nav.route!.destination, 'Canal loop');
      expect(nav.phase, NavPhase.riding, reason: 'reaching the start is not the arrival');
    });

    test('already on the route, or asked to follow from here: no lead-in', () async {
      location.here = GpsFix(at(300, 510));
      await nav.startGpx(saved());
      expect(nav.toStart, isFalse);
      expect(routing.requests, isEmpty);
      await nav.stop();

      location.here = GpsFix(at(300, 0));
      await nav.startGpx(saved(), from: GpxStart.fromHere);
      expect(nav.toStart, isFalse);
      await fix(300, 0);
      await fix(300, 20);
      expect(nav.latest!.status, GuidanceStatus.offRoute);
      expect(nav.latest!.offRouteDistance, closeTo(480, 2));
      expect(
        routing.requests,
        isEmpty,
        reason: 'a saved route is never replaced by a computed one',
      );
    });

    test('ridden backwards: turn around, reverse the route or ignore', () async {
      location.here = GpsFix(at(600, 500));
      await nav.startGpx(saved(), from: GpxStart.fromHere);
      for (var x = 600.0; x >= 440; x -= 20) {
        await fix(x, 500);
      }
      expect(nav.wrongWay, isTrue);
      expect(halo.sent.last.sublist(0, 7), [1, 1, ...HaloColor.red.bytes, 8, 0]);
      expect(
        halo.sent.where((c) => c[0] == 2 && c.length == 12).length,
        1,
        reason: 'one wrong-way sound',
      );

      var mark = halo.sent.length;
      await nav.reverseRoute();
      expect(halo.since(mark), [(1, 23), (1, 3), (1, 32), (1, 36)]);
      expect(Geo.distance(nav.route!.points.first, at(1000, 500)), lessThan(1));
      await fix(420, 500);
      await fix(400, 500);
      expect(nav.wrongWay, isFalse);
      expect(nav.latest!.status, GuidanceStatus.onRoute);
      expect(nav.remaining, closeTo(400, 2));

      // Backwards again on the reversed route, and this time the rider carries on.
      for (var x = 420.0; x <= 580; x += 20) {
        await fix(x, 500);
      }
      expect(nav.wrongWay, isTrue);
      final warned = nav.latest!;
      nav.ignoreWrongWay();
      expect(nav.wrongWay, isFalse);
      expect(nav.latest!.remaining, warned.remaining);
      expect(
        nav.latest!.distanceToNext,
        warned.distanceToNext,
        reason: 'the screen keeps its distance',
      );
      expect(nav.latest!.backtracked, 0);
      mark = halo.sent.length;
      await fix(600, 500);
      expect(nav.wrongWay, isFalse);
      expect(halo.since(mark), [(1, 3)]);
    });
  });
}
