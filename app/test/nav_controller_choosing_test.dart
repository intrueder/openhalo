// Choosing where to go: search, routes, riding styles, offline and dropped pins.

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/nav/models/riding_style.dart';
import 'package:openhalo/nav/models/route_option.dart';
import 'package:openhalo/nav/nav_phase.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/nav_fakes.dart';
import 'support/nav_rig.dart';

void main() {
  useNavController();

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
}
