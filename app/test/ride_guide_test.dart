import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/nav/data/recents.dart';
import 'package:openhalo/nav/nav_controller.dart';
import 'package:openhalo/nav/ride_mode.dart';
import 'package:openhalo/ui/core/design_system.dart';
import 'package:openhalo/ui/core/halo/halo_scene.dart';
import 'package:openhalo/ui/core/theme/tokens.dart';
import 'package:openhalo/ui/features/ride/view_models/ride_guide.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/nav_fakes.dart';

/// Guidance on the route, with [next] coming up.
GuidanceUpdate onRoute({Maneuver? next}) =>
    GuidanceUpdate(commands: const [], status: GuidanceStatus.onRoute, remaining: 2000, next: next);

/// Guidance off the route, [away] metres from it.
GuidanceUpdate offRoute(double away, {int? pointer}) => GuidanceUpdate(
  commands: const [],
  status: GuidanceStatus.offRoute,
  remaining: 2000,
  offRouteDistance: away,
  pointerAngle: pointer,
);

/// The texts a guide shows, in reading order.
(String, String, String?, String) words(RideGuide g) => (g.label, g.value, g.unit, g.line);

void main() {
  group('without guidance', () {
    test('before the ride starts', () {
      final g = RideGuide.from(null, metric: true);
      expect(g.scene, const HaloScene.searching());
      expect((g.icon, g.iconLabel, g.hue), (RideIcons.reroute, 'Starting', HaloHue.beam));
      expect(words(g), ('One moment', 'Starting', null, ''));
      expect((g.size, g.turn), (76.0, 0.0));
    });

    test('waiting for GPS, also in compass and free rides', () {
      for (final mode in [RideMode.gps, RideMode.compass, RideMode.free]) {
        final g = RideGuide.from(mode, metric: true);
        expect(g.scene, const HaloScene.searching());
        expect((g.icon, g.iconLabel, g.hue), (RideIcons.gps, 'Waiting for GPS', HaloHue.beam));
        expect(words(g), ('Waiting for GPS', 'Finding you', null, 'Stay in the open for a moment'));
        expect(g.size, 76);
      }
    });

    test('rerouting', () {
      final g = RideGuide.from(RideMode.rerouting, metric: true);
      expect(g.scene, const HaloScene.searching());
      expect((g.icon, g.iconLabel), (RideIcons.reroute, 'Finding a new route'));
      expect(words(g), ('Keep riding', 'New route', null, 'Ready in a few seconds'));
    });

    test('the wrong way', () {
      final g = RideGuide.from(RideMode.wrongWay, metric: true);
      expect(g.scene, const HaloScene.wrongWay());
      expect((g.icon, g.iconLabel, g.hue), (OhIcons.turnAround, 'Turn around', HaloHue.stray));
      expect(words(g), ('You are following the route backwards', 'Turn around', null, ''));
      expect(g.size, 72);
    });

    test('arrived, naming the ride', () {
      final g = RideGuide.from(RideMode.arrived, title: 'Bakery', metric: true);
      expect(g.scene, const HaloScene.arrived());
      expect((g.icon, g.hue), (RideIcons.arrived, HaloHue.go));
      expect(words(g), ('You have arrived at', 'Arrived', null, 'Bakery'));
      expect(g.size, 96);
    });
  });

  group('off route', () {
    test('before the heading is known, shows only the distance', () {
      final g = RideGuide.from(RideMode.offRoute, latest: offRoute(240), metric: true);
      expect(g.scene, const HaloScene(HaloKind.searching, hue: HaloHue.stray));
      expect((g.icon, g.iconLabel, g.hue), (RideIcons.gps, 'Off route', HaloHue.stray));
      expect(words(g), ('Off route. The route is', '240', 'm', 'away. Ride on to see which way'));
      expect((g.size, g.turn), (168.0, 0.0));
    });

    test('with a heading, points back to the route', () {
      final g = RideGuide.from(
        RideMode.offRoute,
        latest: offRoute(240, pointer: -90),
        metric: true,
      );
      expect(g.scene, HaloScene.offRoute(270));
      expect((g.icon, g.iconLabel), (OhIcons.turnStraight, 'The route is at -90 degrees'));
      expect(g.turn, 270);
      expect(words(g), ('Off route. Head this way for', '240', 'm', 'back to the route'));
    });

    test('in miles and feet', () {
      final g = RideGuide.from(RideMode.offRoute, latest: offRoute(3000), metric: false);
      expect((g.value, g.unit), ('1.9', 'mi'));
    });
  });

  group('on a route', () {
    test('approaching a named turn', () {
      final g = RideGuide.from(
        RideMode.approach,
        latest: onRoute(next: const Maneuver(pointIndex: 3, angle: 90, text: 'Main Street')),
        ahead: 120,
        metric: true,
      );
      expect(g.scene, HaloScene.turn(angle: 90, distance: 120));
      expect((g.icon, g.iconLabel, g.hue), (OhIcons.turnRight, 'Turn right', HaloHue.go));
      expect(words(g), ('Turn right in', '120', 'm', 'Main Street'));
    });

    test('approaching a turn with no street name leaves the line empty', () {
      final g = RideGuide.from(
        RideMode.approach,
        latest: onRoute(next: const Maneuver(pointIndex: 3, angle: -40, text: 'Turn left')),
        ahead: 80,
        metric: true,
      );
      expect(g.scene, HaloScene.turn(angle: 315, distance: 80));
      expect(words(g), ('Bear left in', '80', 'm', ''));
    });

    test('straight on, then the next turn', () {
      final named = RideGuide.from(
        RideMode.onRoute,
        latest: onRoute(next: const Maneuver(pointIndex: 3, angle: 90, text: 'Main Street')),
        ahead: 1500,
        metric: true,
      );
      expect(named.scene, HaloScene.turn(angle: 0, distance: 1500));
      expect((named.icon, named.iconLabel), (OhIcons.turnStraight, 'Continue straight'));
      expect(words(named), ('Straight on for', '1.5', 'km', 'then Main Street'));

      final plain = RideGuide.from(
        RideMode.onRoute,
        latest: onRoute(next: const Maneuver(pointIndex: 3, angle: 90, text: 'Turn right')),
        ahead: 1500,
        metric: true,
      );
      expect(plain.line, 'then turn right');
    });

    test('straight on to the destination', () {
      final g = RideGuide.from(
        RideMode.onRoute,
        latest: onRoute(),
        ahead: 600,
        destination: 'Bakery',
        metric: true,
      );
      expect(words(g), ('Straight on for', '600', 'm', 'Bakery'));
    });
  });

  test('turn shapes by sharpness and side', () {
    expect(turnShape(10).phrase, 'Keep straight');
    expect((turnShape(45).phrase, turnShape(45).ring), ('Bear right', 45.0));
    expect((turnShape(-100).phrase, turnShape(-100).ring), ('Turn left', 270.0));
    expect((turnShape(170).phrase, turnShape(170).ring), ('Turn around', 180.0));
  });

  group('from a controller', () {
    late NavController nav;

    setUp(() {
      final store = MemoryStore();
      nav = NavController(
        halo: FakeHalo(),
        routing: FakeRouting(),
        location: FakeLocation(),
        settings: AppSettings(store),
        recents: Recents(store),
      );
    });

    tearDown(() => nav.dispose());

    test('reads nothing it does not need before guidance comes', () {
      expect(nav.latest, isNull);
      expect(words(RideGuide.of(null, nav, metric: true)), ('One moment', 'Starting', null, ''));
      expect(RideGuide.of(RideMode.gps, nav, metric: true).value, 'Finding you');
      expect(RideGuide.of(RideMode.rerouting, nav, metric: true).value, 'New route');
    });
  });
}
