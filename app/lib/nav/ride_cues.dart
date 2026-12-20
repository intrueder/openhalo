import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sh2_core/sh2_core.dart';

import 'nav_controller.dart';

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

/// The phone's vibrations; replaced in tests to count them.
class Haptics {
  const Haptics();

  Future<void> heavy() => HapticFeedback.heavyImpact();
  Future<void> long() => HapticFeedback.vibrate();
  Future<void> click() => HapticFeedback.selectionClick();
}

/// What the rider feels and sees on the ring as a ride goes on: a vibration before each turn and
/// on leaving the route, and new rain shown on the ring for a moment.
class RideCues extends ChangeNotifier {
  RideCues({this.haptics = const Haptics()});

  final Haptics haptics;

  /// How long the ring shows the rain: two laps of 1.1 seconds.
  static const rainLaps = Duration(milliseconds: 2200);

  RideMode? _mode;

  /// The turn the rider was last told about, and how often: at 100 m, at 20 m.
  int? _cuedTurn;
  int _cues = 0;
  Timer? _pulses;

  bool _rainKnown = false;
  bool _rainWaiting = false;
  bool _rainOnRing = false;
  Timer? _rainTimer;

  /// The ring shows the rain instead of the guidance.
  bool get rainOnRing => _rainOnRing;

  /// Takes in the ride's state: [mode] is null once the ride is over. [turnVibration] is the
  /// rider's choice for the turn cues; leaving the route always vibrates.
  void follow(
    NavController nav,
    RideMode? mode, {
    required bool rain,
    required bool turnVibration,
  }) {
    if (mode != _mode) {
      _mode = mode;
      switch (mode) {
        case RideMode.offRoute:
          _pulse(3, haptics.heavy);
        case RideMode.wrongWay:
          unawaited(haptics.long());
        case RideMode.arrived:
          unawaited(haptics.heavy());
          _pulse(2, haptics.click, const Duration(milliseconds: 220));
        default:
      }
    }
    _cueTurn(nav, mode, turnVibration);
    _followRain(nav, mode, rain);
  }

  /// Vibrates 100 m and 20 m before a turn: twice short for right, once long for left.
  void _cueTurn(NavController nav, RideMode? mode, bool enabled) {
    final next = nav.latest?.next;
    if ((mode != RideMode.approach && mode != RideMode.onRoute) || next == null) return;
    if (next.pointIndex != _cuedTurn) {
      _cuedTurn = next.pointIndex;
      _cues = 0;
    }
    final distance = distanceAhead(nav);
    final due = distance <= 20 ? 2 : (distance <= 100 ? 1 : 0);
    if (due <= _cues) return;
    _cues = due;
    if (!enabled) return;
    next.angle > 0 ? _pulse(2, haptics.heavy) : unawaited(haptics.long());
  }

  /// [count] pulses, [every] apart.
  void _pulse(
    int count,
    Future<void> Function() pulse, [
    Duration every = const Duration(milliseconds: 160),
  ]) {
    _pulses?.cancel();
    unawaited(pulse());
    var left = count - 1;
    if (left == 0) return;
    _pulses = Timer.periodic(every, (timer) {
      unawaited(pulse());
      if (--left == 0) timer.cancel();
    });
  }

  /// The ring shows new rain once, for two laps, and waits while a turn is under 100 m away.
  void _followRain(NavController nav, RideMode? mode, bool rain) {
    if (!rain) {
      _rainKnown = _rainWaiting = false;
    } else if (!_rainKnown) {
      _rainKnown = _rainWaiting = true;
    }
    final turnNear = mode == RideMode.approach && distanceAhead(nav) < 100;
    if (!_rainWaiting || turnNear) return;
    _rainWaiting = false;
    _rainOnRing = true;
    _rainTimer?.cancel();
    _rainTimer = Timer(rainLaps, () {
      _rainOnRing = false;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _pulses?.cancel();
    _rainTimer?.cancel();
    super.dispose();
  }
}
