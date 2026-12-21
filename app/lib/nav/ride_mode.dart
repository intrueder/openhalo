import 'dart:math' as math;

import 'package:sh2_core/sh2_core.dart';

import 'nav_controller.dart';
import 'nav_phase.dart';

/// What the riding screen shows, from the state of a [NavController] that is riding or has
/// just arrived.
enum RideMode { gps, onRoute, approach, offRoute, rerouting, wrongWay, arrived, compass, free }

/// From this many metres the screen names the coming turn, and the arc on the ring starts to
/// grow.
const approachWithin = 300.0;

/// Metres to the coming turn, or to the destination when no turn is left. The state the
/// controller makes up when a wrong-way warning is ignored carries no distance, so that one is
/// measured on the route.
double distanceAhead(NavController nav) {
  final latest = nav.latest!;
  final next = latest.next, route = nav.route;
  final madeUp = latest.commands.isEmpty && latest.distanceToNext == 0 && next != null;
  if (!madeUp || route == null || next.pointIndex >= route.points.length) {
    return latest.distanceToNext;
  }
  return math.max(0, route.along(next.pointIndex) - latest.along);
}

/// The mode [nav] is riding in. Only meaningful while it rides or has just arrived.
RideMode rideModeOf(NavController nav) {
  if (nav.phase == NavPhase.arrived) return RideMode.arrived;
  if (nav.waitingForGps) return RideMode.gps;
  if (nav.rerouting) return RideMode.rerouting;
  if (nav.route != null) {
    final latest = nav.latest;
    // A route that was just reversed has no state until the next position.
    if (latest == null) return RideMode.rerouting;
    return switch (latest.status) {
      GuidanceStatus.wrongWay => RideMode.wrongWay,
      GuidanceStatus.offRoute => RideMode.offRoute,
      _ =>
        latest.next != null && distanceAhead(nav) <= approachWithin
            ? RideMode.approach
            : RideMode.onRoute,
    };
  }
  if (nav.compass != null) return RideMode.compass;
  return nav.kind == RideKind.free ? RideMode.free : RideMode.gps;
}
