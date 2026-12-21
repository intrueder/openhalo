/// What one riding state puts on the screen, apart from colours and widgets.
library;

import 'package:sh2_core/sh2_core.dart';

import '../../../../nav/format.dart';
import '../../../../nav/nav_controller.dart';
import '../../../../nav/ride_mode.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/icons/oh_icons.dart';
import '../../../core/theme/tokens.dart';

/// Heavy shapes of the ride screen that [OhIcons] lacks: a 100 grid, 12 stroke.
abstract final class RideIcons {
  static const gps =
      '<circle cx="50" cy="50" r="12"/><path d="M50 12v14M50 74v14M12 50h14M74 50h14"/>';
  static const reroute = '<path d="M80 50a30 30 0 11-10-22M82 14v16H66"/>';
  static const arrived = '<path d="M22 52l20 20 38-42"/>';
}

/// How a turn of [angle] degrees (positive is right) is drawn, said, and shown on the ring.
({String icon, String phrase, double ring}) turnShape(int angle) {
  final sharpness = angle.abs();
  final right = angle > 0;
  if (sharpness < 20) return (icon: OhIcons.turnStraight, phrase: 'Keep straight', ring: 0);
  if (sharpness < 60) {
    return right
        ? (icon: OhIcons.turnSlightRight, phrase: 'Bear right', ring: 45)
        : (icon: OhIcons.turnSlightLeft, phrase: 'Bear left', ring: 315);
  }
  if (sharpness <= 150) {
    return right
        ? (icon: OhIcons.turnRight, phrase: 'Turn right', ring: 90)
        : (icon: OhIcons.turnLeft, phrase: 'Turn left', ring: 270);
  }
  return (icon: OhIcons.turnAround, phrase: 'Turn around', ring: 180);
}

/// The ring, the shape inside it and the words under it for a ride with a route, or for one
/// that has not found its way yet.
final class RideGuide {
  const RideGuide({
    required this.scene,
    required this.icon,
    required this.iconLabel,
    required this.hue,
    this.turn = 0,
    required this.label,
    required this.value,
    this.unit,
    this.size = 168,
    this.line = '',
  });

  /// The guide for [nav] riding in [mode]; [mode] is null while the ride has not started.
  factory RideGuide.of(RideMode? mode, NavController nav, {required bool metric}) => RideGuide.from(
    mode,
    latest: nav.latest,
    ahead: mode == RideMode.approach || mode == RideMode.onRoute ? distanceAhead(nav) : 0,
    title: nav.title,
    destination: nav.route?.destination ?? '',
    metric: metric,
  );

  /// The guide from the plain values it needs: [latest] guidance (set in the route modes),
  /// metres [ahead] to the coming turn or the end, the ride's [title] and the route's
  /// [destination].
  factory RideGuide.from(
    RideMode? mode, {
    GuidanceUpdate? latest,
    double ahead = 0,
    String title = '',
    String destination = '',
    required bool metric,
  }) {
    Quantity distance(double metres) => formatDistance(metres, metric: metric);
    switch (mode) {
      case null:
        return const RideGuide(
          scene: HaloScene.searching(),
          icon: RideIcons.reroute,
          iconLabel: 'Starting',
          hue: HaloHue.beam,
          label: 'One moment',
          value: 'Starting',
          size: 76,
        );
      case RideMode.gps || RideMode.compass || RideMode.free:
        return const RideGuide(
          scene: HaloScene.searching(),
          icon: RideIcons.gps,
          iconLabel: 'Waiting for GPS',
          hue: HaloHue.beam,
          label: 'Waiting for GPS',
          value: 'Finding you',
          size: 76,
          line: 'Stay in the open for a moment',
        );
      case RideMode.rerouting:
        return const RideGuide(
          scene: HaloScene.searching(),
          icon: RideIcons.reroute,
          iconLabel: 'Finding a new route',
          hue: HaloHue.beam,
          label: 'Keep riding',
          value: 'New route',
          size: 76,
          line: 'Ready in a few seconds',
        );
      case RideMode.wrongWay:
        return const RideGuide(
          scene: HaloScene.wrongWay(),
          icon: OhIcons.turnAround,
          iconLabel: 'Turn around',
          hue: HaloHue.stray,
          label: 'You are following the route backwards',
          value: 'Turn around',
          size: 72,
        );
      case RideMode.arrived:
        return RideGuide(
          scene: const HaloScene.arrived(),
          icon: RideIcons.arrived,
          iconLabel: 'Arrived',
          hue: HaloHue.go,
          label: 'You have arrived at',
          value: 'Arrived',
          size: 96,
          line: title,
        );
      case RideMode.offRoute:
        final away = distance(latest!.offRouteDistance);
        final angle = latest.pointerAngle;
        // Until the rider has moved, nobody knows which way they face.
        if (angle == null) {
          return RideGuide(
            scene: const HaloScene(HaloKind.searching, hue: HaloHue.stray),
            icon: RideIcons.gps,
            iconLabel: 'Off route',
            hue: HaloHue.stray,
            label: 'Off route. The route is',
            value: away.value,
            unit: away.unit,
            line: 'away. Ride on to see which way',
          );
        }
        final clockwise = (angle % 360).toDouble();
        return RideGuide(
          scene: HaloScene.offRoute(clockwise),
          icon: OhIcons.turnStraight,
          iconLabel: 'The route is at $angle degrees',
          hue: HaloHue.stray,
          turn: clockwise,
          label: 'Off route. Head this way for',
          value: away.value,
          unit: away.unit,
          line: 'back to the route',
        );
      case RideMode.approach:
        final next = latest!.next!;
        final shape = turnShape(next.angle);
        final left = distance(ahead);
        return RideGuide(
          scene: HaloScene.turn(angle: shape.ring, distance: ahead),
          icon: shape.icon,
          iconLabel: shape.phrase,
          hue: HaloHue.go,
          label: '${shape.phrase} in',
          value: left.value,
          unit: left.unit,
          line: next.text == Maneuver.plainText(next.angle) ? '' : next.text,
        );
      case RideMode.onRoute:
        final next = latest!.next;
        final left = distance(ahead);
        return RideGuide(
          scene: HaloScene.turn(angle: 0, distance: ahead),
          icon: OhIcons.turnStraight,
          iconLabel: 'Continue straight',
          hue: HaloHue.go,
          label: 'Straight on for',
          value: left.value,
          unit: left.unit,
          line: next == null
              ? destination
              : 'then ${next.text == Maneuver.plainText(next.angle) ? next.text.toLowerCase() : next.text}',
        );
    }
  }

  final HaloScene scene;

  /// The shape inside the ring, as SVG, and what a screen reader says for it.
  final String icon;
  final String iconLabel;
  final HaloHue hue;

  /// Degrees the shape is turned by, for the pointer back to the route.
  final double turn;

  /// The line above the big figure, the figure and its unit, its size, and the line under it.
  final String label;
  final String value;
  final String? unit;
  final double size;
  final String line;
}
