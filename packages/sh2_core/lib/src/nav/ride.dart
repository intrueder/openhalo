import 'elevation.dart';
import 'geo.dart';
import 'guidance.dart';

/// What a ride was for.
enum RideKind { route, gpx, compass, free }

/// The numbers of a ride so far. Speeds are in metres per second.
class RideMetrics {
  const RideMetrics({
    this.distance = 0,
    this.elapsed = Duration.zero,
    this.moving = Duration.zero,
    this.speed = 0,
    this.maxSpeed = 0,
    this.climb = 0,
  });

  /// Metres ridden.
  final double distance;

  /// Time since the start, stops included.
  final Duration elapsed;

  /// Time spent moving.
  final Duration moving;
  final double speed;
  final double maxSpeed;

  /// Metres climbed.
  final double climb;

  /// Over the time spent moving, so that a red light does not slow the ride down.
  double get averageSpeed =>
      moving.inMilliseconds < 1000 ? 0 : distance / (moving.inMilliseconds / 1000);
}

/// A finished ride.
class RideSummary {
  RideSummary({
    required this.title,
    required this.kind,
    required this.start,
    required this.end,
    required this.metrics,
    required List<GeoPoint> trace,
  }) : trace = List.unmodifiable(trace);

  factory RideSummary.fromJson(Map<String, dynamic> json) {
    final trace = (json['trace'] as List).cast<num>();
    return RideSummary(
      title: json['title'] as String,
      kind: RideKind.values.byName(json['kind'] as String),
      start: DateTime.parse(json['start'] as String),
      end: DateTime.parse(json['end'] as String),
      metrics: RideMetrics(
        distance: (json['distance'] as num).toDouble(),
        elapsed: Duration(seconds: json['elapsed'] as int),
        moving: Duration(seconds: json['moving'] as int),
        maxSpeed: (json['maxSpeed'] as num).toDouble(),
        climb: (json['climb'] as num).toDouble(),
      ),
      trace: [
        for (var i = 0; i + 1 < trace.length; i += 2)
          GeoPoint(trace[i].toDouble(), trace[i + 1].toDouble()),
      ],
    );
  }

  /// Where the ride went, or what it was: the destination, the route's name, "Free ride".
  final String title;
  final RideKind kind;
  final DateTime start;
  final DateTime end;

  /// The final numbers; [RideMetrics.speed] is 0.
  final RideMetrics metrics;

  /// The line ridden, thinned.
  final List<GeoPoint> trace;

  Map<String, dynamic> toJson() => {
    'title': title,
    'kind': kind.name,
    'start': start.toIso8601String(),
    'end': end.toIso8601String(),
    'distance': metrics.distance.round(),
    'elapsed': metrics.elapsed.inSeconds,
    'moving': metrics.moving.inSeconds,
    'maxSpeed': (metrics.maxSpeed * 100).round() / 100,
    'climb': metrics.climb.round(),
    'trace': [
      for (final p in trace) ...[_round6(p.latitude), _round6(p.longitude)],
    ],
  };

  static double _round6(double v) => (v * 1e6).round() / 1e6;
}

/// Measures a ride from its GPS fixes.
///
/// A phone at rest reports positions that wander by a few metres: only movement at
/// [movingSpeed] or more, between two fixes of decent accuracy, counts as riding.
class RideRecorder {
  RideRecorder({required this.start});

  final DateTime start;

  /// Metres per second below which the rider is taken to be stopped.
  static const movingSpeed = 1.0;

  /// A fix with an estimated error above this many metres is not used.
  static const worstAccuracy = 30.0;

  /// Faster than any bicycle, in metres per second: a jump of the GPS.
  static const _jumpSpeed = 30.0;

  /// The speed shown falls to zero when no fix came for this long.
  static const _stale = Duration(seconds: 5);
  static const _maxTrace = 4000;

  double _distance = 0;
  Duration _moving = Duration.zero;
  double _speed = 0;
  double _maxSpeed = 0;
  // The height from a GPS is rougher than its position, hence a higher threshold than a map's.
  final _climb = ClimbTracker(threshold: 5);
  GpsFix? _last;
  DateTime? _lastTime;
  final _trace = <GeoPoint>[];
  double _traceSpacing = 10;

  /// The line ridden so far, with a point every 10 m or more.
  List<GeoPoint> get trace => List.unmodifiable(_trace);

  /// The latest usable position.
  GpsFix? get last => _last;

  /// Takes one fix, received at [time].
  void add(GpsFix fix, DateTime time) {
    if (fix.accuracy > worstAccuracy) return;
    final last = _last, lastTime = _lastTime;
    _last = fix;
    _lastTime = time;
    if (last == null || lastTime == null) {
      _speed = fix.speed ?? 0;
      _trace.add(fix.position);
      return;
    }
    final seconds = time.difference(lastTime).inMilliseconds / 1000;
    if (seconds <= 0) return;
    final step = Geo.distance(last.position, fix.position);
    final speed = fix.speed ?? step / seconds;
    _speed = speed;
    if (speed < movingSpeed || step / seconds > _jumpSpeed) return;
    _distance += step;
    _moving += time.difference(lastTime);
    if (speed > _maxSpeed && speed <= _jumpSpeed) _maxSpeed = speed;
    final altitude = fix.altitude;
    if (altitude != null) _climb.add(altitude);
    if (Geo.distance(_trace.last, fix.position) >= _traceSpacing) {
      _trace.add(fix.position);
      if (_trace.length > _maxTrace) _thinTrace();
    }
  }

  RideMetrics metrics(DateTime now) {
    final lastTime = _lastTime;
    return RideMetrics(
      distance: _distance,
      elapsed: now.isBefore(start) ? Duration.zero : now.difference(start),
      moving: _moving,
      speed: lastTime == null || now.difference(lastTime) > _stale ? 0 : _speed,
      maxSpeed: _maxSpeed,
      climb: _climb.climb,
    );
  }

  RideSummary finish(DateTime end, {required String title, required RideKind kind}) {
    final m = metrics(end);
    final last = _last;
    return RideSummary(
      title: title,
      kind: kind,
      start: start,
      end: end,
      metrics: RideMetrics(
        distance: m.distance,
        elapsed: m.elapsed,
        moving: m.moving,
        maxSpeed: m.maxSpeed,
        climb: m.climb,
      ),
      trace: [
        ..._trace,
        if (last != null && Geo.distance(_trace.last, last.position) > 1) last.position,
      ],
    );
  }

  /// A very long ride keeps every other point, and from then on one every twice as far.
  void _thinTrace() {
    final kept = [for (var i = 0; i < _trace.length; i += 2) _trace[i]];
    _trace
      ..clear()
      ..addAll(kept);
    _traceSpacing *= 2;
  }
}
