import 'dart:typed_data';

import '../commands.dart';
import 'geo.dart';
import 'heading.dart';
import 'route.dart';

/// One position from the phone's GPS.
class GpsFix {
  const GpsFix(
    this.position, {
    this.accuracy = 10,
    this.altitude,
    this.speed,
    this.course,
    this.time,
  });
  final GeoPoint position;

  /// Estimated horizontal error in metres.
  final double accuracy;

  /// Metres above sea level, when the GPS gives it.
  final double? altitude;

  /// Metres per second, as measured by the GPS (not derived from positions).
  final double? speed;

  /// Direction of travel as measured by the GPS, in degrees clockwise from north. Only
  /// meaningful at speed.
  final double? course;

  /// When the position was taken.
  final DateTime? time;
}

enum GuidanceStatus {
  onRoute,
  offRoute,

  /// On the route, riding it towards its start.
  wrongWay,
  arrived,
}

/// [card], a navigation card from [Sh2Commands.navCard], with [mask] as its carousel mask:
/// every card frame sets the mask, and that builder only knows the default one.
Uint8List navCardWithMask(Uint8List card, int mask) => card
  ..[3] = mask & 0xff
  ..[4] = (mask >> 8) & 0xff;

/// What changed with one GPS fix: the commands for the device and the state for the screen.
class GuidanceUpdate {
  GuidanceUpdate({
    required this.commands,
    required this.status,
    required this.remaining,
    this.along = 0,
    this.next,
    this.distanceToNext = 0,
    this.offRouteDistance = 0,
    this.pointerAngle,
    this.rerouteAdvised = false,
    this.backtracked = 0,
  });

  /// To send to the device, in order.
  final List<Uint8List> commands;
  final GuidanceStatus status;

  /// Metres left to the destination along the route.
  final double remaining;

  /// Metres ridden along the route.
  final double along;

  /// The coming turn; null when only the destination is ahead.
  final Maneuver? next;

  /// Metres to [next], or to the destination when [next] is null.
  final double distanceToNext;

  /// Metres to the route when off route.
  final double offRouteDistance;

  /// When off route: direction of the route relative to the direction of travel, in degrees,
  /// positive to the right. Null while the direction of travel is unknown.
  final int? pointerAngle;

  /// The rider has been well off the route for a while; a new route is worth computing.
  final bool rerouteAdvised;

  /// When riding the wrong way: metres ridden back along the route.
  final double backtracked;

  /// A copy with the given fields replaced. [next] and [pointerAngle] cannot be set to null here.
  GuidanceUpdate copyWith({
    List<Uint8List>? commands,
    GuidanceStatus? status,
    double? remaining,
    double? along,
    Maneuver? next,
    double? distanceToNext,
    double? offRouteDistance,
    int? pointerAngle,
    bool? rerouteAdvised,
    double? backtracked,
  }) => GuidanceUpdate(
    commands: commands ?? this.commands,
    status: status ?? this.status,
    remaining: remaining ?? this.remaining,
    along: along ?? this.along,
    next: next ?? this.next,
    distanceToNext: distanceToNext ?? this.distanceToNext,
    offRouteDistance: offRouteDistance ?? this.offRouteDistance,
    pointerAngle: pointerAngle ?? this.pointerAngle,
    rerouteAdvised: rerouteAdvised ?? this.rerouteAdvised,
    backtracked: backtracked ?? this.backtracked,
  );
}

enum _Display { none, turn, destination, pointer, turnAround }

enum _WrongWay { none, warned, ignored }

/// Follows a rider along a [NavRoute] and decides what the SmartHalo shows.
///
/// The device knows nothing about the route: on each GPS fix, [update] returns the commands to
/// draw the current instruction. Distances and thresholds follow the official app: a turn is
/// announced 95 m ahead and counts as "now" at 20 m.
class Guidance {
  Guidance(
    this.route, {
    this.metric = true,
    this.cardMask = Sh2Commands.navCarouselMask,
    this.wrongWayAfter = 150,
  });

  final NavRoute route;
  bool metric;

  /// Cards of the device's carousel during this ride.
  final int cardMask;

  /// Metres ridden back along the route before the rider is told to turn around.
  final double wrongWayAfter;

  /// Riding this far forward again ends a wrong-way episode.
  static const _forwardAgain = 30.0;

  static const _turnAhead = 95.0;
  static const _turnNow = 20.0;
  static const _destinationAhead = 105.0;
  static const _destinationNow = 50.0;
  static const _arrivalRadius = 30.0;

  double _along = 0;
  int _segment = 0;
  int _nextManeuver = 0;
  int _announced = -1;
  int _offCount = 0;
  bool _wasOff = false;
  bool _located = false;
  bool _arrived = false;
  _Display _display = _Display.none;
  final _heading = HeadingTracker();

  /// Furthest point reached along the route since the rider last joined it, and the lowest
  /// one of the current wrong-way episode.
  double _peak = 0;
  double _low = 0;
  _WrongWay _wrongWay = _WrongWay.none;

  /// Commands that announce the route on the device.
  List<Uint8List> start() => [
    Sh2Commands.navIntro(route.destination),
    Sh2Commands.carouselPosition(0, cardMask),
  ];

  /// Commands that clear the guidance from the device.
  List<Uint8List> stop() {
    _display = _Display.none;
    return [Sh2Commands.navPointerOff(), Sh2Commands.navOff()];
  }

  /// Content for the carousel's navigation card, which the device requests while showing it.
  Uint8List navigationCard() {
    final next = _next;
    final card = _wrongWay == _WrongWay.warned
        ? Sh2Commands.navCard(distance: 0, angle: 180, text: _turnAround, metric: metric)
        : Sh2Commands.navCard(
            distance: (next == null ? route.length - _along : route.along(next.pointIndex) - _along)
                .round(),
            angle: next?.angle ?? 0,
            text: next?.text ?? route.destination,
            metric: metric,
          );
    return navCardWithMask(card, cardMask);
  }

  static const _turnAround = 'Turn around';

  /// The rider chose to carry on against the route: no warning until they ride it forward again.
  void ignoreWrongWay() {
    if (_wrongWay == _WrongWay.warned) _wrongWay = _WrongWay.ignored;
  }

  Maneuver? get _next =>
      _nextManeuver < route.maneuvers.length ? route.maneuvers[_nextManeuver] : null;

  /// Direction of travel in degrees, from the last positions; null until the rider has moved.
  double? get heading => _heading.heading;

  GuidanceUpdate update(GpsFix fix) {
    if (_arrived) {
      return GuidanceUpdate(commands: const [], status: GuidanceStatus.arrived, remaining: 0);
    }
    _heading.add(fix);

    // Look near the last known position first, so that a route crossing itself does not make
    // the rider jump; search the whole route only when that fails.
    final limit = fix.accuracy.clamp(0, 30) + 20;
    var windowStart = _segment, windowEnd = _segment + 1;
    while (windowStart > 0 && route.along(windowStart) > _along - 150) {
      windowStart--;
    }
    while (windowEnd < route.points.length - 1 && route.along(windowEnd) < _along + 300) {
      windowEnd++;
    }
    var hit = route.nearest(fix.position, from: windowStart, to: windowEnd);
    if (hit.distance > limit) {
      final anywhere = route.nearest(fix.position);
      if (anywhere.distance < hit.distance) hit = anywhere;
    }

    if (hit.distance > limit) {
      _offCount++;
    } else {
      _offCount = 0;
      _along = hit.along;
      _segment = hit.segment;
      _trackDirection(joined: _wasOff || !_located);
      _located = true;
      while (_next != null && _along > route.along(_next!.pointIndex) + 8) {
        _nextManeuver++;
      }
    }
    final remaining = route.length - _along;
    // One stray fix is not enough, unless it is far off.
    if (_offCount >= 2 || (_offCount == 1 && hit.distance > limit + 30)) {
      return _offRoute(fix, hit.distance, route.pointAt(hit.along), remaining);
    }

    final commands = <Uint8List>[];
    if (_wasOff) {
      _wasOff = false;
      commands.add(Sh2Commands.playSound(Sh2Commands.infoTrack));
    }

    if (_wrongWay == _WrongWay.warned) {
      final first = _display != _Display.turnAround;
      _show(_Display.turnAround, commands);
      if (first) commands.add(Sh2Commands.playSound(Sh2Commands.wrongWayTrack));
      commands.add(Sh2Commands.navTurnAround(distance: 0, text: _turnAround, metric: metric));
      return GuidanceUpdate(
        commands: commands,
        status: GuidanceStatus.wrongWay,
        remaining: remaining,
        along: _along,
        next: _next,
        backtracked: _peak - _along,
      );
    }

    if (remaining < 80 && Geo.distance(fix.position, route.points.last) < _arrivalRadius) {
      _arrived = true;
      _display = _Display.none;
      return GuidanceUpdate(
        commands: [
          ...commands,
          Sh2Commands.navPointerOff(),
          Sh2Commands.navOff(),
          Sh2Commands.playSound(Sh2Commands.arrivalTrack),
          Sh2Commands.navDestination(
            progress: 100,
            distance: 0,
            text: route.destination,
            metric: metric,
          ),
        ],
        status: GuidanceStatus.arrived,
        remaining: 0,
      );
    }

    final next = _next;
    final distance = next == null
        ? remaining
        : (route.along(next.pointIndex) - _along).clamp(0.0, double.infinity);
    if (next != null && distance < _turnAhead) {
      _show(_Display.turn, commands);
      if (_announced != _nextManeuver) {
        _announced = _nextManeuver;
        commands.add(Sh2Commands.playSound(Sh2Commands.turnAheadTrack));
      }
      // A second arc announces the turn after this one when it follows closely.
      final after = _nextManeuver + 1 < route.maneuvers.length
          ? route.maneuvers[_nextManeuver + 1]
          : null;
      final afterDistance = after == null ? 0.0 : route.along(after.pointIndex) - _along;
      final afterProgress = after == null ? 0 : _progress(afterDistance, _turnNow, _turnAhead);
      commands.add(
        Sh2Commands.navTurn(
          angle: next.angle,
          progress: _progress(distance, _turnNow, _turnAhead),
          distance: distance.round(),
          text: next.text,
          nextAngle: afterProgress > 0 ? after!.angle : 0,
          nextProgress: afterProgress,
          nextDistance: afterProgress > 0 ? afterDistance.round() : 0,
          metric: metric,
        ),
      );
    } else if (next == null && remaining < _destinationAhead) {
      _show(_Display.destination, commands);
      commands.add(
        Sh2Commands.navDestination(
          progress: _progress(remaining, _destinationNow, _destinationAhead),
          distance: remaining.round(),
          text: route.destination,
          metric: metric,
        ),
      );
    } else {
      _show(_Display.none, commands);
    }
    return GuidanceUpdate(
      commands: commands,
      status: GuidanceStatus.onRoute,
      remaining: remaining,
      along: _along,
      next: next,
      distanceToNext: distance,
    );
  }

  GuidanceUpdate _offRoute(GpsFix fix, double distance, GeoPoint target, double remaining) {
    final commands = <Uint8List>[];
    _show(_Display.pointer, commands);
    _wasOff = true;
    final heading = this.heading;
    final angle = heading == null
        ? null
        : Geo.turn(heading, Geo.bearing(fix.position, target)).round();
    commands.add(
      angle == null
          ? Sh2Commands.navPointerStandby(
              distance: distance.round(),
              text: 'Ride to calibrate',
              metric: metric,
            )
          : Sh2Commands.navPointer(
              angle: angle,
              distance: distance.round(),
              text: 'Return to route',
              metric: metric,
            ),
    );
    return GuidanceUpdate(
      commands: commands,
      status: GuidanceStatus.offRoute,
      remaining: remaining,
      along: _along,
      next: _next,
      offRouteDistance: distance,
      pointerAngle: angle,
      rerouteAdvised: _offCount >= 6 && distance > 50,
    );
  }

  /// Switches what the device shows, clearing the previous kind of drawing first.
  void _show(_Display display, List<Uint8List> commands) {
    if (display == _display) return;
    if (_display == _Display.pointer) {
      commands.add(Sh2Commands.navPointerOff());
      // The pointer's text stays on the display unless navigation is cleared too.
      if (display == _Display.none) commands.add(Sh2Commands.navOff());
    } else if (_display != _Display.none) {
      commands.add(Sh2Commands.navOff());
    }
    _display = display;
  }

  /// 100 at [near] metres or less, 0 at [far] or more, linear in between.
  static int _progress(double distance, double near, double far) =>
      (100 * (far - distance) / (far - near)).round().clamp(0, 100);

  /// Follows whether the rider advances along the route. [joined] marks the first position on
  /// the route, at the start or after being off it: wherever that is, the count starts there.
  void _trackDirection({required bool joined}) {
    if (joined) {
      _peak = _along;
      _wrongWay = _WrongWay.none;
    } else if (_wrongWay == _WrongWay.none) {
      if (_along >= _peak) {
        _peak = _along;
      } else if (_peak - _along >= wrongWayAfter && !_headsAlongRoute) {
        _wrongWay = _WrongWay.warned;
        _low = _along;
      }
    } else if (_along < _low) {
      _low = _along;
    } else if (_along > _low + _forwardAgain) {
      _wrongWay = _WrongWay.none;
      _peak = _along;
    }
  }

  /// Whether the direction of travel is known and is the route's: then a drop of the position
  /// along the route is a jump between two passes of the same road, not a rider going back.
  bool get _headsAlongRoute {
    final heading = this.heading;
    return heading != null && Geo.turn(heading, route.bearingAt(_along)).abs() < 90;
  }
}
