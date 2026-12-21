import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/nav/card_settings.dart';
import 'package:openhalo/nav/daily_goal.dart';
import 'package:openhalo/nav/halo_port.dart';
import 'package:openhalo/nav/location.dart';
import 'package:openhalo/nav/nav_controller.dart';
import 'package:openhalo/nav/recents.dart';
import 'package:openhalo/nav/ride_store.dart';
import 'package:openhalo/nav/routing.dart';
import 'package:openhalo/settings.dart';
import 'package:sh2_core/sh2_core.dart';

/// A point [east] and [north] metres from a fixed origin.
GeoPoint at(double east, double north) {
  const lat0 = 46.0, lon0 = 7.0;
  const metresPerDegree = 6371000 * pi / 180;
  return GeoPoint(
    lat0 + north / metresPerDegree,
    lon0 + east / (metresPerDegree * cos(lat0 * pi / 180)),
  );
}

/// A device that records what it is sent.
class FakeHalo extends ChangeNotifier implements HaloPort {
  final sent = <Uint8List>[];
  final incoming = StreamController<Uint8List>.broadcast();

  /// While set, a send stays in flight until it completes.
  Completer<void>? gate;

  @override
  bool ready = true;

  @override
  int? batteryPercent = 80;

  @override
  Listenable get changes => this;

  @override
  Stream<Uint8List> get events => incoming.stream;

  @override
  Future<void> send(Iterable<Uint8List> commands) async {
    if (!ready) return;
    for (final command in commands) {
      sent.add(command);
      await gate?.future;
    }
  }

  void setReady(bool value) {
    ready = value;
    notifyListeners();
  }

  /// The (service, command) of everything sent from index [from] on.
  List<(int, int)> since(int from) => [for (final c in sent.skip(from)) (c[0], c[1])];
}

class FakeLocation implements LocationSource {
  final fixes = StreamController<GpsFix>.broadcast();
  GpsFix here = GpsFix(at(0, 0));
  bool allowed = true;

  @override
  Future<GpsFix> current() async => allowed ? here : throw LocationException('no permission');

  @override
  Stream<GpsFix> positions() => fixes.stream;

  @override
  Future<GeoPoint?> lastKnown() async => allowed ? here.position : null;
}

class FakeRouting implements RoutingService {
  final requests = <GeoPoint>[];
  final styles = <RidingStyle>[];
  bool offline = false;
  bool refuses = false;
  bool heights = true;

  void _check() {
    if (offline) throw RoutingException('Routing failed: offline', offline: true);
    if (refuses) throw RoutingException('Routing failed: No path could be found');
  }

  @override
  Future<List<Place>> search(String query, {GeoPoint? near}) async {
    _check();
    return query == 'nowhere'
        ? const []
        : [Place(name: 'Bakery', detail: 'Bern', position: at(500, -300))];
  }

  @override
  Future<Place?> reverse(GeoPoint point) async {
    _check();
    return Place(name: 'Mill Lane', detail: 'Bern', position: point);
  }

  /// East to x = 500, then south to the destination; the alternative goes south first.
  @override
  Future<List<RouteOption>> options(
    GeoPoint from,
    Place to, {
    RidingStyle style = RidingStyle.city,
    int alternatives = 2,
  }) async {
    _check();
    requests.add(from);
    styles.add(style);
    final corner = GeoPoint(from.latitude, to.position.longitude);
    final other = GeoPoint(to.position.latitude, from.longitude);
    return [
      RouteOption(
        route: NavRoute(
          points: [from, corner, to.position],
          maneuvers: const [Maneuver(pointIndex: 1, angle: 90, text: 'Mill Lane')],
          destination: to.name,
        ),
        time: const Duration(minutes: 4),
      ),
      if (alternatives > 0)
        RouteOption(
          route: NavRoute(
            points: [from, other, to.position],
            maneuvers: const [Maneuver(pointIndex: 1, angle: -90, text: 'Lake Road')],
            destination: to.name,
          ),
          time: const Duration(minutes: 3),
        ),
    ];
  }

  @override
  Future<ElevationProfile?> elevation(NavRoute route) async => heights
      ? ElevationProfile([
          const ElevationSample(0, 400),
          ElevationSample(route.length, route.maneuvers.first.angle > 0 ? 430 : 410),
        ])
      : null;
}

void main() {
  late FakeHalo halo;
  late FakeLocation location;
  late FakeRouting routing;
  late MemoryStore store;
  late AppSettings settings;
  late Recents recents;
  late NavController nav;
  late DateTime now;

  final bakery = Place(name: 'Bakery', detail: 'Bern', position: at(500, -300));

  /// A position reached at 5 m/s from the one before.
  Future<void> fix(double east, double north, {double? speed, double? course}) async {
    final to = at(east, north);
    now = now.add(
      Duration(milliseconds: (Geo.distance(location.here.position, to) / 5 * 1000).round() + 1),
    );
    location.here = GpsFix(to, speed: speed, course: course);
    location.fixes.add(location.here);
    await pumpEventQueue();
  }

  NavController create({
    Duration arrivalHold = const Duration(seconds: 10),
    Duration retryEvery = const Duration(minutes: 5),
    RideStore? rides,
    DailyGoal? goal,
    CardSettings? cards,
  }) => NavController(
    halo: halo,
    routing: routing,
    location: location,
    settings: settings,
    recents: recents,
    rides: rides,
    goal: goal,
    cards: cards,
    arrivalHold: arrivalHold,
    retryEvery: retryEvery,
    clock: () => now,
  );

  Future<void> startTo(Place place) async {
    await nav.choose(place);
    await nav.startRide();
  }

  setUp(() {
    now = DateTime(2026, 12, 17, 18, 4);
    halo = FakeHalo();
    location = FakeLocation();
    routing = FakeRouting();
    store = MemoryStore();
    settings = AppSettings(store);
    recents = Recents(store);
    nav = create();
  });

  tearDown(() => nav.dispose());

  group('choosing', () {
    test('search lists places and reports an empty result', () async {
      await nav.search('bakery');
      expect(nav.results.single.name, 'Bakery');
      expect(nav.error, isNull);
      await nav.search('nowhere');
      expect(nav.error, contains('No place found'));
      // Without the location permission the search still works.
      location.allowed = false;
      await nav.search('bakery');
      expect(nav.results, isNotEmpty);
      expect(nav.phase, NavPhase.idle);
    });

    test('a chosen place shows its routes, with heights as they arrive', () async {
      await nav.choose(bakery);
      expect(nav.phase, NavPhase.preview);
      expect(nav.destination, bakery);
      expect(nav.options.length, 2);
      expect(nav.option!.distance, closeTo(800, 2));
      expect(nav.option!.time, const Duration(minutes: 4));
      expect(nav.option!.turns, 1);
      expect(nav.straightLine, closeTo(583, 2));
      await pumpEventQueue();
      expect(nav.options.map((o) => o.climb), [30, 10]);
      expect(routeTraits(nav.options), [
        {RouteTrait.shortest},
        {RouteTrait.fastest, RouteTrait.flattest},
      ]);
      nav.selectOption(1);
      expect(nav.option!.route.maneuvers.single.text, 'Lake Road');
      nav.selectOption(5);
      expect(nav.selected, 1);
      expect(recents.places, isEmpty, reason: 'a place only looked at is not a destination yet');
      nav.clear();
      expect(nav.phase, NavPhase.idle);
      expect(nav.destination, isNull);
    });

    test('routes without heights are still offered', () async {
      routing.heights = false;
      await nav.choose(bakery);
      await pumpEventQueue();
      expect(nav.options.first.climb, isNull);
      expect(routeTraits(nav.options)[1], {RouteTrait.fastest});
    });

    test('the riding style is remembered and asks for new routes', () async {
      expect(nav.style, RidingStyle.city);
      await nav.choose(bakery);
      await nav.setStyle(RidingStyle.trails);
      expect(routing.styles, [RidingStyle.city, RidingStyle.trails]);
      expect(nav.phase, NavPhase.preview);
      nav.dispose();
      nav = create();
      expect(nav.style, RidingStyle.trails);
    });

    test('a refusal and a missing location are shown, and the phase returns to idle', () async {
      routing.refuses = true;
      await nav.choose(bakery);
      expect(nav.phase, NavPhase.idle);
      expect(nav.error, contains('No path'));
      routing.refuses = false;
      location.allowed = false;
      await nav.choose(bakery);
      expect(nav.phase, NavPhase.idle);
      expect(nav.error, 'no permission');
    });

    test('offline is its own state: retry, or compass to the place chosen', () async {
      routing.offline = true;
      await nav.choose(bakery);
      expect(nav.phase, NavPhase.offline);
      expect(nav.error, isNull);
      expect(nav.destination, bakery);
      await nav.retry();
      expect(nav.phase, NavPhase.offline);
      routing.offline = false;
      await nav.retry();
      expect(nav.phase, NavPhase.preview);

      routing.offline = true;
      nav.clear();
      await nav.search('bakery');
      expect(nav.phase, NavPhase.offline);
      expect(nav.destination, isNull, reason: 'nowhere to point a compass at');
      await nav.choose(bakery);
      await nav.startCompass();
      expect(nav.phase, NavPhase.riding);
      expect(nav.kind, RideKind.compass);
    });

    test('offline, the request is tried again by itself', () async {
      nav.dispose();
      nav = create(retryEvery: const Duration(milliseconds: 20));
      routing.offline = true;
      await nav.choose(bakery);
      expect(nav.phase, NavPhase.offline);
      final phases = <NavPhase>[];
      nav.addListener(() => phases.add(nav.phase));
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(phases.toSet(), {NavPhase.offline}, reason: 'quiet retries do not flash a spinner');
      routing.offline = false;
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(nav.phase, NavPhase.preview);
      final requests = routing.requests.length;
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(routing.requests.length, requests, reason: 'once through, it stops trying');
    });

    test('a dropped pin is described when online and usable when not', () async {
      await nav.dropPin(at(200, 200));
      expect(nav.phase, NavPhase.pinned);
      expect(nav.destination!.name, 'Dropped pin');
      expect(nav.destination!.detail, 'Near Mill Lane');
      await nav.choose(nav.destination!);
      expect(nav.phase, NavPhase.preview);

      routing.offline = true;
      await nav.dropPin(at(300, 300));
      expect(nav.phase, NavPhase.pinned);
      expect(nav.destination!.detail, '');
      expect(Geo.distance(nav.destination!.position, at(300, 300)), lessThan(1));
    });
  });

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
      await fix(500, -290);
      expect(nav.phase, NavPhase.arrived);
      final mark = halo.sent.length;
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(halo.since(mark), [(1, 23), (1, 3)]);
      expect(nav.phase, NavPhase.arrived);
      await nav.stop();
      expect(halo.sent.length, mark + 2, reason: 'the device is cleared once');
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
      expect(halo.since(mark), [(1, 23), (1, 3)]);
      await fix(460, 0);
      expect(halo.sent.length, mark + 2, reason: 'no guidance after the end');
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
      expect(halo.since(mark), isEmpty, reason: 'nothing to draw on a free ride');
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
