import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/nav/models/riding_style.dart';
import 'package:openhalo/nav/ride_session.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/nav_fakes.dart';

void main() {
  late FakeHalo halo;
  late FakeLocation location;
  late DateTime now;
  late List<GpsFix> positions;
  late int arrivals;

  setUp(() {
    halo = FakeHalo();
    location = FakeLocation();
    now = DateTime(2026, 12, 20, 10);
    positions = [];
    arrivals = 0;
  });

  RideSession session(RideKind kind, {CompassGuidance? compass}) => RideSession(
    kind: kind,
    title: 'Test ride',
    halo: halo,
    routing: FakeRouting(),
    location: location,
    settings: AppSettings(MemoryStore()),
    guide: (route) => Guidance(route, metric: true, cardMask: 0),
    style: () => RidingStyle.city,
    compass: compass,
    clock: () => now,
    onChanged: () {},
    onPosition: positions.add,
    onArrived: () => arrivals++,
    onEnded: (_) async {},
    onLocationFailed: (_) {},
  );

  /// Rides to [east] metres from the start at 5 m/s.
  Future<void> rideTo(double east) async {
    final to = at(east, 0);
    now = now.add(Duration(seconds: (Geo.distance(location.here.position, to) / 5).round() + 1));
    location.here = GpsFix(to);
    location.fixes.add(location.here);
    await pumpEventQueue();
  }

  test('a ride ended before its start reached the device never follows the positions', () async {
    halo.gate = Completer<void>();
    final ride = session(
      RideKind.compass,
      compass: CompassGuidance(target: at(500, 0), title: 'East', metric: true, cardMask: 0),
    );
    final started = ride.start();
    ride.end();
    halo.gate!.complete();
    await started;
    await rideTo(100);
    expect(positions, isEmpty);
  });

  test('a ride too short to keep has no summary; a longer one has', () async {
    var ride = session(RideKind.free);
    await ride.start();
    await rideTo(20);
    expect(ride.finish(), isNull);
    expect(ride.summary, isNull);

    location.here = GpsFix(at(0, 0));
    ride = session(RideKind.free);
    await ride.start();
    for (var x = 0.0; x <= 200; x += 25) {
      await rideTo(x);
    }
    expect(positions, isNotEmpty);
    final summary = ride.finish();
    expect(summary!.title, 'Test ride');
    expect(summary.metrics.distance, closeTo(200, 2));
    expect(ride.metrics.distance, 0, reason: 'the recording ended');
    expect(ride.finish(), isNull, reason: 'a ride ends once');
  });

  test('a compass ride arrives once, and the device is cleared once', () async {
    final ride = session(
      RideKind.compass,
      compass: CompassGuidance(target: at(60, 0), title: 'Near', metric: true, cardMask: 0),
    );
    await ride.start();
    for (var x = 20.0; x <= 80; x += 20) {
      await rideTo(x);
    }
    expect(arrivals, 1);
    final before = halo.sent.length;
    await ride.clearDevice();
    final cleared = halo.sent.length;
    expect(cleared, greaterThan(before));
    await ride.clearDevice();
    expect(halo.sent.length, cleared);
  });

  Uint8List straight(int distance) =>
      Sh2Commands.navTurn(angle: 0, progress: 0, distance: distance, text: 'Test ride');

  test('a free ride keeps a straight turn with the distance ridden on the device', () async {
    final ride = session(RideKind.free);
    await ride.start();
    expect(halo.sent, [straight(0)]);

    for (var x = 0.0; x <= 100; x += 25) {
      await rideTo(x);
    }
    expect(ride.metrics.distance, greaterThan(90));
    expect(halo.sent.last, straight(ride.metrics.distance.round()));

    halo.sent.clear();
    ride.resendStart();
    await pumpEventQueue();
    expect(halo.sent, [straight(ride.metrics.distance.round())]);
  });

  test('the end of a free ride takes the turn off the device, once', () async {
    final ride = session(RideKind.free);
    await ride.start();
    ride.finish();
    halo.sent.clear();
    await ride.clearDevice();
    expect(halo.sent, [Sh2Commands.navPointerOff(), Sh2Commands.navOff()]);
    await ride.clearDevice();
    expect(halo.sent, hasLength(2));
  });
}
