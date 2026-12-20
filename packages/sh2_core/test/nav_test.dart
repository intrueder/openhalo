import 'dart:math';
import 'dart:typed_data';

import 'package:sh2_core/sh2_core.dart';
import 'package:test/test.dart';

/// A point [east] and [north] metres from a fixed origin.
GeoPoint at(double east, double north) {
  const lat0 = 46.0, lon0 = 7.0;
  const metresPerDegree = 6371000 * pi / 180;
  return GeoPoint(
    lat0 + north / metresPerDegree,
    lon0 + east / (metresPerDegree * cos(lat0 * pi / 180)),
  );
}

/// 500 m east, a right turn, then 300 m south.
NavRoute lRoute() => NavRoute(
  points: [at(0, 0), at(250, 0), at(500, 0), at(500, -150), at(500, -300)],
  maneuvers: const [Maneuver(pointIndex: 2, angle: 90, text: 'Station Road')],
  destination: 'Home',
);

bool isCommand(Uint8List c, int service, int command) => c[0] == service && c[1] == command;

void main() {
  group('geometry', () {
    test('distance and bearing', () {
      expect(Geo.distance(at(0, 0), at(300, 400)), closeTo(500, 0.5));
      expect(Geo.bearing(at(0, 0), at(100, 0)), closeTo(90, 0.1));
      expect(Geo.bearing(at(0, 0), at(0, -100)), closeTo(180, 0.1));
      expect(Geo.turn(350, 20), 30);
      expect(Geo.turn(20, 350), -30);
      expect(Geo.meanBearing([350, 10]), anyOf(closeTo(0, 0.01), closeTo(360, 0.01)));
    });

    test('projection on a segment', () {
      final hit = Geo.project(at(40, 30), at(0, 0), at(100, 0));
      expect(hit.distance, closeTo(30, 0.1));
      expect(hit.fraction, closeTo(0.4, 0.001));
      expect(Geo.project(at(-50, 0), at(0, 0), at(100, 0)).fraction, 0);
    });

    test('route length, positions and corner angle', () {
      final route = lRoute();
      expect(route.length, closeTo(800, 1));
      expect(Geo.distance(route.pointAt(600), at(500, -100)), lessThan(1));
      expect(route.angleAt(2), closeTo(90, 1));
      expect(route.angleAt(1), closeTo(0, 1));
      // A corner rounded over several short segments still measures as one turn.
      final rounded = NavRoute(
        points: [at(0, 0), at(90, 0), at(97, -3), at(100, -10), at(100, -100)],
        maneuvers: const [],
        destination: 'x',
      );
      expect(rounded.angleAt(2), closeTo(90, 2));
    });
  });

  group('guidance', () {
    test('a ride along the route: quiet, turn, quiet, destination, arrival', () {
      final guidance = Guidance(lRoute());
      expect(guidance.start().first.sublist(0, 3), [1, 32, 2]);

      // Far from the turn: nothing to draw.
      var u = guidance.update(GpsFix(at(100, 2)));
      expect(u.status, GuidanceStatus.onRoute);
      expect(u.commands, isEmpty);
      expect(u.next!.text, 'Station Road');
      expect(u.distanceToNext, closeTo(400, 1));
      expect(u.remaining, closeTo(700, 1));

      // 60 m before the turn: a sound once, then the arc.
      u = guidance.update(GpsFix(at(440, 0)));
      expect(u.commands.length, 2);
      expect(isCommand(u.commands[0], 2, 0), isTrue);
      final turn = u.commands[1];
      expect(turn.sublist(0, 5), [1, 17, 67, 255, 255]);
      expect(turn.sublist(5, 7), [0, 90]);
      expect(turn[7], closeTo(47, 1), reason: 'progress at 60 m of 95..20');
      expect(turn.sublist(14, 18), [0, 0, 0, 60]);
      expect(String.fromCharCodes(turn.sublist(22, turn.length - 1)), 'Station Road');

      // 10 m before: progress 100, no second sound.
      u = guidance.update(GpsFix(at(490, 0)));
      expect(u.commands.single[7], 100);

      // Past the turn: the arc is cleared, once.
      u = guidance.update(GpsFix(at(500, -40)));
      expect(u.commands.single, [1, 3]);
      expect(u.next, isNull);
      u = guidance.update(GpsFix(at(500, -80)));
      expect(u.commands, isEmpty);

      // 80 m before the end: the destination ring.
      u = guidance.update(GpsFix(at(500, -220)));
      expect(u.commands.single.sublist(0, 7), [1, 1, 67, 255, 255, 0, 45]);
      expect(String.fromCharCodes(u.commands.single.sublist(11, 15)), 'Home');

      // Arrival.
      u = guidance.update(GpsFix(at(500, -285)));
      expect(u.status, GuidanceStatus.arrived);
      expect(u.commands.map((c) => (c[0], c[1])), [(1, 23), (1, 3), (2, 0), (1, 1)]);
      expect(guidance.update(GpsFix(at(500, -290))).commands, isEmpty);
    });

    test('off route: pointer back to the route, then advice to reroute', () {
      final guidance = Guidance(lRoute());
      guidance.update(GpsFix(at(100, 0)));
      guidance.update(GpsFix(at(110, 0)));
      guidance.update(GpsFix(at(120, 0)));
      // Riding north-east, away from the route.
      var u = guidance.update(GpsFix(at(130, 35)));
      expect(u.status, GuidanceStatus.onRoute, reason: 'one stray fix is tolerated');
      u = guidance.update(GpsFix(at(140, 62)));
      expect(u.status, GuidanceStatus.offRoute);
      expect(u.offRouteDistance, closeTo(62, 1));
      final pointer = u.commands.single;
      expect(pointer.sublist(0, 5), [1, 22, 30, 255, 255]);
      // The route is due south; the rider heads roughly north-north-east: about a U-turn.
      expect(u.pointerAngle!.abs(), greaterThan(120));
      expect(u.rerouteAdvised, isFalse);
      for (var i = 1; i <= 5; i++) {
        u = guidance.update(GpsFix(at(140 + 10.0 * i, 60 + 10.0 * i)));
      }
      expect(u.rerouteAdvised, isTrue);

      // Back on the route: pointer cleared, a sound, and the display reset.
      u = guidance.update(GpsFix(at(300, 3)));
      expect(u.status, GuidanceStatus.onRoute);
      expect(u.commands.map((c) => (c[0], c[1])), [(2, 0), (1, 23), (1, 3)]);
    });

    test('starting away from the route with no direction yet shows the standby pointer', () {
      final guidance = Guidance(lRoute());
      final u = guidance.update(GpsFix(at(0, 200)));
      expect(u.status, GuidanceStatus.offRoute);
      expect(u.pointerAngle, isNull);
      expect(u.commands.single.sublist(0, 2), [1, 24]);
    });

    test('poor GPS accuracy widens the corridor', () {
      final guidance = Guidance(lRoute());
      guidance.update(GpsFix(at(100, 0)));
      for (var i = 0; i < 4; i++) {
        expect(
          guidance.update(GpsFix(at(110 + 10.0 * i, 40), accuracy: 30)).status,
          GuidanceStatus.onRoute,
        );
      }
    });

    test('two close turns show a second arc', () {
      final route = NavRoute(
        points: [at(0, 0), at(200, 0), at(200, -40), at(400, -40)],
        maneuvers: const [
          Maneuver(pointIndex: 1, angle: 90, text: 'A'),
          Maneuver(pointIndex: 2, angle: -90, text: 'B'),
        ],
        destination: 'x',
      );
      final guidance = Guidance(route);
      final u = guidance.update(GpsFix(at(180, 0)));
      final turn = u.commands.last;
      expect(turn.sublist(11, 13), [0xff, 0xa6], reason: 'next angle -90 as int16');
      expect(turn[13], closeTo(47, 1), reason: 'second turn is 60 m away');
      expect(turn.sublist(18, 22), [0, 0, 0, 60]);
    });

    test('imperial distances are sent in feet with the top bit set', () {
      final u = Guidance(lRoute(), metric: false).update(GpsFix(at(440, 0)));
      expect(u.commands.last.sublist(14, 18), [0x80, 0, 0, 197]);
    });

    test('navigation card describes the coming turn', () {
      final guidance = Guidance(lRoute())..update(GpsFix(at(100, 0)));
      final card = guidance.navigationCard();
      expect(card.sublist(0, 7), [1, 35, 0, 0xfd, 0x02, 0, 0]);
      expect(card.sublist(7, 11), [0, 0, 1, 0x90]);
      expect(card.sublist(11, 13), [0, 90]);
    });
  });
}
