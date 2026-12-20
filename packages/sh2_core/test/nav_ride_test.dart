import 'dart:math';
import 'dart:typed_data';

import 'package:sh2_core/sh2_core.dart';
import 'package:test/test.dart';

import 'nav_test.dart' show at, isCommand;

final t0 = DateTime(2026, 12, 17, 18, 4);

/// A fix [seconds] after [t0].
GpsFix fixAt(
  double east,
  double north,
  int seconds, {
  double accuracy = 5,
  double? altitude,
  double? speed,
}) => GpsFix(
  at(east, north),
  accuracy: accuracy,
  altitude: altitude,
  speed: speed,
  time: t0.add(Duration(seconds: seconds)),
);

void main() {
  group('heading', () {
    test('comes from the GPS course at speed, from positions otherwise', () {
      final byCourse = HeadingTracker();
      byCourse.add(GpsFix(at(0, 0), speed: 5, course: 90));
      expect(byCourse.heading, isNull, reason: 'one sample is not a direction yet');
      byCourse.add(GpsFix(at(1, 0), speed: 5, course: 92));
      expect(byCourse.heading, closeTo(91, 0.1));

      // At walking pace the course is noise: only the positions count, once they are apart.
      final byPosition = HeadingTracker();
      for (var i = 0; i < 4; i++) {
        byPosition.add(GpsFix(at(0, 6.0 * i), speed: 1, course: 200));
      }
      expect(byPosition.heading, anyOf(closeTo(0, 0.5), closeTo(360, 0.5)));
    });
  });

  group('turn detection', () {
    test('a wobbly recorded L has one right turn at its corner', () {
      final random = Random(7);
      double noise() => random.nextDouble() * 3 - 1.5;
      final line = [
        for (var x = 0.0; x < 300; x += 7) at(x, noise()),
        for (var y = 0.0; y >= -200; y -= 7) at(300 + noise(), y),
      ];
      final route = routeFromLine(line, destination: 'Loop');
      expect(route.points.length, lessThan(line.length ~/ 2));
      expect(route.length, closeTo(500, 10));
      expect(route.maneuvers.length, 1);
      final turn = route.maneuvers.single;
      expect(turn.angle, closeTo(90, 12));
      expect(turn.text, 'Turn right');
      expect(Geo.distance(route.points[turn.pointIndex], at(300, 0)), lessThan(10));
    });

    test('a rounded corner is one turn, a gentle bend is none', () {
      final corner = [
        at(0, 0), at(100, 0), at(190, 0), //
        for (var a = 10; a <= 80; a += 10)
          at(190 + 10 * sin(a * pi / 180), 10 - 10 * cos(a * pi / 180)),
        at(200, 10), at(200, 100), at(200, 200),
      ];
      final route = routeFromLine(corner, destination: 'x', tolerance: 0.5);
      expect(route.maneuvers.length, 1);
      expect(route.maneuvers.single.angle, closeTo(-90, 10));
      expect(route.maneuvers.single.text, 'Turn left');

      final bend = routeFromLine([
        at(0, 0),
        at(200, 0),
        at(400, 60),
        at(600, 60),
      ], destination: 'x');
      expect(bend.maneuvers, isEmpty);
    });

    test('repeated points are dropped and a single spot is refused', () {
      expect(simplifyLine([at(0, 0), at(0, 0), at(50, 0), at(100, 0), at(100, 0)], 4).length, 2);
      expect(() => routeFromLine([at(0, 0), at(0, 0)], destination: 'x'), throwsArgumentError);
    });

    test('a reversed route swaps the side of its turns', () {
      final route = NavRoute(
        points: [at(0, 0), at(500, 0), at(500, -300)],
        maneuvers: const [Maneuver(pointIndex: 1, angle: 90, text: 'Station Road')],
        destination: 'Home',
      );
      final back = route.reversed(destination: 'Start');
      expect(Geo.distance(back.points.first, at(500, -300)), lessThan(0.1));
      expect(back.destination, 'Start');
      expect(back.maneuvers.single.pointIndex, 1);
      expect(back.maneuvers.single.angle, -90);
      expect(back.maneuvers.single.text, 'Turn left');
      expect(back.angleAt(1), closeTo(-90, 1));
      expect(route.bearingAt(100), closeTo(90, 0.5));
      expect(back.bearingAt(100), anyOf(closeTo(0, 0.5), closeTo(360, 0.5)));
    });
  });

  group('elevation', () {
    test('climb ignores ripples and counts real rises', () {
      expect(ElevationProfile.climbOf([100, 101, 100, 102, 100, 101]), 0);
      expect(ElevationProfile.climbOf([100, 102, 104, 110, 108, 104, 100, 120]), 30);
    });

    test('a profile knows its extremes, thins and survives JSON', () {
      final profile = ElevationProfile([
        for (var i = 0; i <= 100; i++) ElevationSample(i * 100.0, 50 + 40 * sin(i * pi / 100)),
      ]);
      expect(profile.highest.distance, 5000);
      expect(profile.highest.elevation, closeTo(90, 0.01));
      expect(profile.lowest.elevation, closeTo(50, 0.01));
      expect(profile.climb, closeTo(40, 3));
      final thin = profile.thinned(11);
      expect(thin.samples.length, 11);
      expect(thin.samples.last.distance, 10000);
      final copy = ElevationProfile.fromJson(profile.toJson());
      expect(copy.samples.length, 101);
      expect(copy.samples[50].elevation, closeTo(90, 0.1));
    });
  });

  group('wrong way', () {
    // 2 km east, then a right turn and 300 m south.
    NavRoute longRoute() => NavRoute(
      points: [at(0, 0), at(1000, 0), at(2000, 0), at(2000, -300)],
      maneuvers: const [Maneuver(pointIndex: 2, angle: 90, text: 'Station Road')],
      destination: 'Home',
    );

    test('riding back along the route for 150 m asks to turn around, with one sound', () {
      final g = Guidance(longRoute());
      for (var x = 400.0; x <= 600; x += 20) {
        expect(g.update(GpsFix(at(x, 0))).status, GuidanceStatus.onRoute);
      }
      final sounds = <Uint8List>[];
      GuidanceUpdate? update;
      for (var x = 580.0; x >= 460; x -= 20) {
        update = g.update(GpsFix(at(x, 0)));
        expect(update.status, GuidanceStatus.onRoute, reason: 'only ${600 - x} m back');
      }
      for (var x = 440.0; x >= 380; x -= 20) {
        update = g.update(GpsFix(at(x, 0)));
        expect(update.status, GuidanceStatus.wrongWay);
        sounds.addAll(update.commands.where((c) => isCommand(c, 2, 0)));
        // "Turn around" is the destination command with a red ring and step 8.
        final shown = update.commands.last;
        expect(shown.sublist(0, 7), [1, 1, ...HaloColor.red.bytes, 8, 0]);
        expect(String.fromCharCodes(shown.sublist(11, shown.length - 1)), 'Turn around');
      }
      expect(sounds.length, 1);
      expect(sounds.single.sublist(4), Sh2Commands.wrongWayTrack);
      expect(update!.backtracked, closeTo(220, 1));
      final card = g.navigationCard();
      expect(card.sublist(11, 13), [0, 180]);

      // Forward again: the warning ends after 30 m and the display is cleared.
      expect(g.update(GpsFix(at(400, 0))).status, GuidanceStatus.wrongWay);
      final forward = g.update(GpsFix(at(420, 0)));
      expect(forward.status, GuidanceStatus.onRoute);
      expect(isCommand(forward.commands.first, 1, 3), isTrue);
    });

    test('an ignored warning stays quiet until the rider has ridden forward again', () {
      final g = Guidance(longRoute());
      g.update(GpsFix(at(600, 0)));
      for (var x = 580.0; x >= 440; x -= 20) {
        g.update(GpsFix(at(x, 0)));
      }
      g.ignoreWrongWay();
      for (var x = 420.0; x >= 100; x -= 20) {
        final update = g.update(GpsFix(at(x, 0)));
        expect(update.status, GuidanceStatus.onRoute);
        expect(update.commands.where((c) => isCommand(c, 1, 1)), isEmpty);
      }
      // Forward for a while, then back again: a new warning.
      for (var x = 120.0; x <= 300; x += 20) {
        g.update(GpsFix(at(x, 0)));
      }
      GuidanceUpdate? update;
      for (var x = 280.0; x >= 120; x -= 20) {
        update = g.update(GpsFix(at(x, 0)));
      }
      expect(update!.status, GuidanceStatus.wrongWay);
    });

    test('joining the route far from where it was left is not riding it backwards', () {
      final g = Guidance(longRoute());
      g.update(GpsFix(at(1500, 0)));
      g.update(GpsFix(at(1520, 0)));
      // Away from the route, then back onto it a kilometre earlier, riding forward.
      for (var i = 1; i <= 4; i++) {
        expect(g.update(GpsFix(at(1500 - 250.0 * i, 200))).status, GuidanceStatus.offRoute);
      }
      for (var x = 500.0; x <= 600; x += 20) {
        expect(g.update(GpsFix(at(x, 0))).status, GuidanceStatus.onRoute);
      }
    });

    test('the threshold can be set', () {
      final g = Guidance(longRoute(), wrongWayAfter: 60);
      g.update(GpsFix(at(600, 0)));
      g.update(GpsFix(at(570, 0)));
      expect(g.update(GpsFix(at(545, 0))).status, GuidanceStatus.onRoute);
      expect(g.update(GpsFix(at(530, 0))).status, GuidanceStatus.wrongWay);
    });
  });

  group('carousel mask', () {
    test('the intro and the navigation card carry the mask of the ride', () {
      final route = NavRoute(
        points: [at(0, 0), at(500, 0)],
        maneuvers: const [],
        destination: 'Home',
      );
      final g = Guidance(route, cardMask: 0x0241);
      expect(g.start().last.sublist(0, 5), [1, 36, 0, 0x41, 0x02]);
      expect(g.navigationCard().sublist(0, 5), [1, 35, 0, 0x41, 0x02]);
      expect(Guidance(route).navigationCard().sublist(3, 5), [0xfd, 0x02]);
    });
  });

  group('compass', () {
    test('standby until the heading is known, then a white pointer relative to it', () {
      final c = CompassGuidance(target: at(0, 1000), title: 'Market', cardMask: 0x0241);
      expect([for (final s in c.start()) (s[0], s[1])], [(1, 32), (1, 36)]);
      var update = c.update(GpsFix(at(0, 0)));
      expect(update.pointerAngle, isNull);
      expect(update.distance, closeTo(1000, 1));
      expect(isCommand(update.commands.single, 1, 24), isTrue);

      // Riding east: the target, to the north, is 90 degrees to the left.
      c.update(GpsFix(at(10, 0)));
      c.update(GpsFix(at(20, 0)));
      update = c.update(GpsFix(at(30, 0)));
      expect(update.pointerAngle, closeTo(-90, 3));
      expect(update.bearing, anyOf(closeTo(358.3, 0.5), closeTo(0, 0.5)));
      final pointer = update.commands.single;
      expect(pointer.sublist(0, 5), [1, 22, 0, 0, 255]);
      expect(String.fromCharCodes(pointer.sublist(11, pointer.length - 1)), 'Market');
      expect(c.navigationCard().sublist(0, 5), [1, 35, 0, 0x41, 0x02]);
    });

    test('the GPS course gives the heading at once when riding', () {
      final c = CompassGuidance(target: at(1000, 0), title: 'Market');
      c.update(GpsFix(at(0, 0), speed: 5, course: 0));
      expect(c.update(GpsFix(at(0, 5), speed: 5, course: 0)).pointerAngle, closeTo(90, 2));
    });

    test('arrival clears the pointer, plays the sound and shows the full ring once', () {
      final c = CompassGuidance(target: at(0, 100), title: 'Market', metric: false);
      expect(c.update(GpsFix(at(0, 40))).arrived, isFalse);
      final update = c.update(GpsFix(at(0, 80)));
      expect(update.arrived, isTrue);
      expect([for (final s in update.commands) (s[0], s[1])], [(1, 23), (1, 3), (2, 0), (1, 1)]);
      expect(c.update(GpsFix(at(0, 90))).commands, isEmpty);
    });
  });

  group('ride recorder', () {
    test('adds up distance, times, speeds and climb', () {
      final ride = RideRecorder(start: t0);
      // 60 s at 5 m/s eastwards, climbing 20 m; then stopped for 30 s with a wandering GPS.
      for (var s = 0; s <= 60; s++) {
        ride.add(fixAt(5.0 * s, 0, s, altitude: 400 + s / 3), t0.add(Duration(seconds: s)));
      }
      final random = Random(3);
      for (var s = 61; s <= 90; s++) {
        ride.add(
          fixAt(300 + random.nextDouble() * 0.8, random.nextDouble() * 0.8, s, altitude: 420),
          t0.add(Duration(seconds: s)),
        );
      }
      final m = ride.metrics(t0.add(const Duration(seconds: 90)));
      expect(m.distance, closeTo(300, 1));
      expect(m.elapsed, const Duration(seconds: 90));
      expect(m.moving, const Duration(seconds: 60));
      expect(m.averageSpeed, closeTo(5, 0.05));
      expect(m.maxSpeed, closeTo(5, 0.05));
      expect(m.speed, lessThan(1));
      expect(m.climb, closeTo(20, 5));
      expect(ride.trace.length, inInclusiveRange(20, 32));
      // With no fix for a while, the speed shown is zero.
      expect(ride.metrics(t0.add(const Duration(seconds: 120))).speed, 0);
    });

    test('poor fixes, GPS jumps and the measured speed', () {
      final ride = RideRecorder(start: t0);
      ride.add(fixAt(0, 0, 0), t0);
      ride.add(fixAt(200, 0, 1, accuracy: 80), t0.add(const Duration(seconds: 1)));
      ride.add(fixAt(5000, 0, 2), t0.add(const Duration(seconds: 2)));
      expect(ride.metrics(t0.add(const Duration(seconds: 2))).distance, 0);
      // The GPS says "stopped" although the positions moved: stopped it is.
      ride.add(fixAt(5004, 0, 3, speed: 0.2), t0.add(const Duration(seconds: 3)));
      expect(ride.metrics(t0.add(const Duration(seconds: 3))).distance, 0);
      ride.add(fixAt(5010, 0, 4, speed: 6), t0.add(const Duration(seconds: 4)));
      final m = ride.metrics(t0.add(const Duration(seconds: 4)));
      expect(m.distance, closeTo(6, 0.1));
      expect(m.speed, 6);
      expect(m.maxSpeed, 6);
    });

    test('a summary survives JSON', () {
      final ride = RideRecorder(start: t0);
      for (var s = 0; s <= 100; s++) {
        ride.add(fixAt(6.0 * s, 0, s), t0.add(Duration(seconds: s)));
      }
      final summary = ride.finish(
        t0.add(const Duration(seconds: 130)),
        title: 'Market',
        kind: RideKind.compass,
      );
      expect(summary.metrics.elapsed, const Duration(seconds: 130));
      expect(summary.metrics.speed, 0);
      final copy = RideSummary.fromJson(summary.toJson());
      expect(copy.title, 'Market');
      expect(copy.kind, RideKind.compass);
      expect(copy.start, t0);
      expect(copy.metrics.distance, closeTo(600, 1));
      expect(copy.metrics.moving, const Duration(seconds: 100));
      expect(copy.metrics.averageSpeed, closeTo(6, 0.05));
      expect(copy.trace.length, summary.trace.length);
      expect(Geo.distance(copy.trace.last, at(600, 0)), lessThan(1));
    });

    test('an empty ride still gives a summary', () {
      final summary = RideRecorder(start: t0).finish(t0, title: 'Free ride', kind: RideKind.free);
      expect(summary.trace, isEmpty);
      expect(summary.metrics.distance, 0);
    });
  });
}
