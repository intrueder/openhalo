import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sh2_core/sh2_core.dart';

import '../core/settings.dart';
import 'data/daily_goal.dart';
import 'data/location.dart';
import 'data/routing_service.dart';
import 'halo_port.dart';
import 'models/place.dart';
import 'models/riding_style.dart';
import 'models/route_option.dart';

/// One ride from its start to its end: the guidance or the compass, the recording, rerouting,
/// and what the device shows. [NavController] starts a new one for every ride and keeps the
/// last one until the rider leaves its summary.
class RideSession {
  RideSession({
    required this.kind,
    required this.title,
    required this.halo,
    required this.routing,
    required this.location,
    required this.settings,
    required this.guide,
    required this.style,
    required this.onChanged,
    required this.onPosition,
    required this.onArrived,
    required this.onEnded,
    required this.onLocationFailed,
    required DateTime Function() clock,
    this.goal,
    this._guidance,
    this._compass,
    this._then,
    this._rerouteTo,
    this._planned,
    this.arrivalHold = const Duration(seconds: 10),
    this.rerouteCooldown = const Duration(seconds: 30),
  }) : _clock = clock,
       _recorder = RideRecorder(start: clock());

  final RideKind kind;

  /// What the ride is called: the destination, the saved route, "Free ride".
  final String title;

  final HaloPort halo;
  final RoutingService routing;
  final LocationSource location;
  final AppSettings settings;
  final DailyGoal? goal;

  /// The guidance along a route, with the rider's units and cards.
  final Guidance Function(NavRoute route) guide;

  /// The riding style for a new route on the way.
  final RidingStyle Function() style;

  /// Called whenever something the ride screen shows changed.
  final void Function() onChanged;
  final void Function(GpsFix fix) onPosition;

  /// Called at the destination, before the screens hear of it.
  final void Function() onArrived;

  /// Called with a ride that ended at its destination and is worth keeping.
  final Future<void> Function(RideSummary ride) onEnded;

  /// Called when the positions stop with an error.
  final void Function(Object error) onLocationFailed;

  /// How long the device shows the destination after arrival.
  final Duration arrivalHold;

  /// The least time between two new routes.
  final Duration rerouteCooldown;
  final DateTime Function() _clock;

  /// Within this many metres of a saved route, the ride to its start is over.
  static const joinDistance = 40.0;

  /// A ride shorter than this many metres is not worth a summary or a place in the list.
  static const _shortestRide = 50.0;

  /// An easy cycling pace in metres per second, for estimates before the rider has one.
  static const _defaultSpeed = 4.5;

  Guidance? _guidance;
  CompassGuidance? _compass;
  NavRoute? _then;
  Place? _rerouteTo;
  RouteOption? _planned;
  RideRecorder? _recorder;
  StreamSubscription<GpsFix>? _positions;
  Timer? _arrivalTimer;
  DateTime? _lastReroute;
  bool _busy = false;
  bool _cleared = true;

  /// [end] ran: work still under way for this ride is dropped.
  bool _over = false;

  /// The recording ended, at the destination or by [finish].
  bool get _finished => _recorder == null;

  /// On the way to the first point of a saved route, by a route or by compass.
  bool get toStart => _then != null;

  /// The route followed right now; null in compass mode and on a free ride.
  NavRoute? get route => _guidance?.route;

  /// The saved route that takes over at its start, while [toStart].
  NavRoute? get upcomingRoute => _then;

  /// A route or a compass guides the rider.
  bool get guiding => _guidance != null || _compass != null;

  /// State after the latest position while following a route.
  GuidanceUpdate? get latest => _latest;
  GuidanceUpdate? _latest;

  /// State after the latest position in compass mode.
  CompassUpdate? get compass => _compassUpdate;
  CompassUpdate? _compassUpdate;

  /// A position has come since the start.
  bool get located => _located;
  bool _located = false;

  bool get rerouting => _rerouting;
  bool _rerouting = false;

  /// The rider follows the route backwards and has not answered yet.
  bool get wrongWay => _latest?.status == GuidanceStatus.wrongWay;

  /// Whether [reverseRoute] makes sense: on a saved route, which is as good one way as the
  /// other. A route to a destination ridden backwards leads away from it.
  bool get canReverse => kind == RideKind.gpx && _guidance != null && !toStart;

  /// The numbers of the ride; zeros once it ended.
  RideMetrics get metrics => _recorder?.metrics(_clock()) ?? const RideMetrics();

  /// The line ridden so far.
  List<GeoPoint> get trace => _recorder?.trace ?? const [];

  /// Metres left: along the route, or in a straight line in compass mode. Null on a free ride
  /// and before the first position.
  double? get remaining => _guidance != null ? _latest?.remaining : _compassUpdate?.distance;

  /// A guess at the time left, from the routing service's pace or the rider's own.
  Duration? get remainingTime {
    final metres = remaining;
    if (metres == null) return null;
    final planned = _planned;
    if (planned != null && _guidance != null && !toStart && planned.distance > 0) {
      return planned.time * (metres / planned.distance);
    }
    final average = metrics.averageSpeed;
    return Duration(seconds: (metres / (average > 1.5 ? average : _defaultSpeed)).round());
  }

  /// The ride that ended, when it was long enough for a summary.
  RideSummary? get summary => _summary;
  RideSummary? _summary;

  /// Shows the start on the device, then follows the positions.
  Future<void> start() async {
    await _send(_startCommands);
    if (_over) return;
    _positions = location.positions().listen(_onFix, onError: onLocationFailed);
  }

  /// A device that connects during the ride gets the intro it missed.
  void resendStart() {
    if (!_finished) unawaited(_send(_startCommands));
  }

  List<Uint8List> get _startCommands =>
      _guidance?.start() ?? _compass?.start() ?? (_freeRide ? [_freeRideTurn()] : const []);
  List<Uint8List> get _stopCommands =>
      _guidance?.stop() ??
      _compass?.stop() ??
      (_freeRide ? [Sh2Commands.navPointerOff(), Sh2Commands.navOff()] : const []);

  bool get _freeRide => kind == RideKind.free;

  /// A straight turn with the distance ridden. Without navigation the firmware only shows its
  /// cards while the bike moves and turns the screen off at a stop; a turn keeps it on.
  Uint8List _freeRideTurn() => Sh2Commands.navTurn(
    angle: 0,
    progress: 0,
    distance: metrics.distance.round(),
    text: title,
    metric: settings.metric,
  );

  Future<void> _send(List<Uint8List> commands) async {
    if (commands.isEmpty) return;
    _cleared = false;
    await halo.send(commands);
  }

  Future<void> _onFix(GpsFix fix) async {
    final recorder = _recorder;
    if (recorder == null) return;
    onPosition(fix);
    _located = true;
    recorder.add(fix, fix.time ?? _clock());
    goal?.setLive(recorder.metrics(_clock()));
    // While the previous instruction is still on its way to the device, the guidance skips
    // this position: it must not get ahead of what the device shows.
    if (_busy) {
      onChanged();
      return;
    }
    _busy = true;
    try {
      final commands = <Uint8List>[...?_joinSavedRoute(fix)];
      var arrived = false, rerouteAdvised = false;
      final guidance = _guidance, compass = _compass;
      if (guidance != null) {
        guidance.metric = settings.metric;
        final update = _latest = guidance.update(fix);
        arrived = update.status == GuidanceStatus.arrived;
        rerouteAdvised = update.rerouteAdvised;
        // The device draws the search for a new route; the pointer would wipe it.
        if (!_rerouting) commands.addAll(update.commands);
      } else if (compass != null) {
        compass.metric = settings.metric;
        final update = _compassUpdate = compass.update(fix);
        arrived = update.arrived;
        commands.addAll(update.commands);
      } else if (_freeRide) {
        commands.add(_freeRideTurn());
      }
      // The start of a saved route is on the route: reaching it is handled above.
      final ended = arrived && _then == null ? _arrive() : null;
      onChanged();
      await _send(commands);
      if (ended != null) await onEnded(ended);
      if (rerouteAdvised) unawaited(_reroute(fix));
    } finally {
      _busy = false;
    }
  }

  /// At the start of the saved route that follows, hands over to it; returns the commands that
  /// switch the device over, or null while not there.
  List<Uint8List>? _joinSavedRoute(GpsFix fix) {
    final then = _then;
    if (then == null ||
        fix.accuracy > joinDistance ||
        then.nearest(fix.position).distance > joinDistance) {
      return null;
    }
    final stop = _stopCommands;
    _guidance = guide(then);
    _compass = null;
    _compassUpdate = null;
    _then = null;
    _rerouteTo = null;
    return [...stop, ..._startCommands];
  }

  /// Ends the recording at the destination; returns the ride when it is worth keeping.
  RideSummary? _arrive() {
    final summary = finish();
    onArrived();
    _arrivalTimer = Timer(arrivalHold, () {
      if (!_over) unawaited(clearDevice());
    });
    return summary;
  }

  Future<void> _reroute(GpsFix fix) async {
    final place = _rerouteTo;
    final now = _clock();
    final last = _lastReroute;
    if (place == null || _rerouting || (last != null && now.difference(last) < rerouteCooldown)) {
      return;
    }
    _lastReroute = now;
    _rerouting = true;
    onChanged();
    await _send([Sh2Commands.navReroute()]);
    try {
      final route = await routing.route(fix.position, place, style: style());
      if (_over || _finished) return;
      final old = _guidance;
      final guidance = _guidance = guide(route);
      _planned = null;
      await _send([...?old?.stop(), ...guidance.start()]);
    } on RoutingException {
      // Offline or no route from here: the pointer keeps leading back to the old route, once
      // the search animation is cleared.
      if (!_over && !_finished) await _send(_stopCommands);
    } finally {
      if (!_over) {
        _rerouting = false;
        onChanged();
      }
    }
  }

  /// Follows the saved route the other way, after a wrong-way warning or at any time.
  Future<void> reverseRoute() async {
    final old = _guidance;
    if (!canReverse || old == null || _finished) return;
    final guidance = _guidance = guide(old.route.reversed());
    _latest = null;
    onChanged();
    await _send([...old.stop(), ...guidance.start()]);
  }

  /// Carries on against the route: no more warning until the rider rides it forward again.
  void ignoreWrongWay() {
    _guidance?.ignoreWrongWay();
    final latest = _latest;
    if (latest != null && latest.status == GuidanceStatus.wrongWay) {
      // The ride screen leaves the warning now, not at the next GPS fix.
      _latest = latest.copyWith(commands: const [], status: GuidanceStatus.onRoute, backtracked: 0);
    }
    onChanged();
  }

  /// The content of the carousel's navigation card; null when nothing guides.
  Uint8List? navigationCard() =>
      _finished ? null : (_guidance?.navigationCard() ?? _compass?.navigationCard());

  /// Stops recording and sets [summary]; returns the ride when it is worth keeping.
  RideSummary? finish() {
    unawaited(_positions?.cancel());
    _positions = null;
    final recorder = _recorder;
    _recorder = null;
    _rerouting = false;
    if (recorder == null) return null;
    final summary = recorder.finish(_clock(), title: title, kind: kind);
    if (summary.metrics.distance < _shortestRide) {
      goal?.discardLive();
      return _summary = null;
    }
    return _summary = summary;
  }

  /// Ends the ride for good: work still under way for it is dropped.
  void end() {
    _over = true;
    _arrivalTimer?.cancel();
    unawaited(_positions?.cancel());
    _positions = null;
  }

  /// Takes the guidance off the device, once.
  Future<void> clearDevice({int? cardMask}) async {
    final commands = [
      ..._stopCommands,
      if (cardMask != null) Sh2Commands.carouselPosition(0, cardMask),
    ];
    _guidance = null;
    _compass = null;
    _then = null;
    _rerouteTo = null;
    if (_cleared) return;
    _cleared = true;
    await halo.send(commands);
  }
}
