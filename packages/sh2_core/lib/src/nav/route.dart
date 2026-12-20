import 'geo.dart';

/// A turn on a route.
class Maneuver {
  const Maneuver({required this.pointIndex, required this.angle, required this.text});

  /// Index in [NavRoute.points] of the point where the turn happens.
  final int pointIndex;

  /// Degrees from -180 to 180; positive is right.
  final int angle;

  /// Shown on the display, usually the street to turn into.
  final String text;

  /// The instruction for a turn of [angle] degrees where no street name is known.
  static String plainText(int angle) => angle > 0 ? 'Turn right' : 'Turn left';
}

/// A route to follow: its line, its turns in order, and the name of its end.
class NavRoute {
  NavRoute({
    required List<GeoPoint> points,
    required List<Maneuver> maneuvers,
    required this.destination,
  }) : points = List.unmodifiable(points),
       maneuvers = List.unmodifiable(maneuvers) {
    if (points.length < 2) throw ArgumentError('a route needs at least two points');
    var total = 0.0;
    _along = [
      0,
      for (var i = 1; i < points.length; i++) total += Geo.distance(points[i - 1], points[i]),
    ];
  }

  final List<GeoPoint> points;
  final List<Maneuver> maneuvers;
  final String destination;
  late final List<double> _along;

  /// Length in metres.
  double get length => _along.last;

  /// Distance in metres from the start to point [index], along the route.
  double along(int index) => _along[index];

  /// The position at [metres] from the start, along the route.
  GeoPoint pointAt(double metres) {
    if (metres <= 0) return points.first;
    if (metres >= length) return points.last;
    var i = 1;
    while (_along[i] < metres) {
      i++;
    }
    final segment = _along[i] - _along[i - 1];
    return Geo.interpolate(
      points[i - 1],
      points[i],
      segment == 0 ? 0 : (metres - _along[i - 1]) / segment,
    );
  }

  /// The turn angle at point [index]: the change of the route's direction between [reach]
  /// metres before and [reach] metres after it, so that a corner drawn as several short segments
  /// still gives its whole angle.
  int angleAt(int index, {double reach = 12}) {
    const baseline = 8.0;
    final at = _along[index];
    final inFrom = pointAt(at - reach - baseline), inTo = pointAt(at - reach);
    final outFrom = pointAt(at + reach), outTo = pointAt(at + reach + baseline);
    if (Geo.distance(inFrom, inTo) < 1 || Geo.distance(outFrom, outTo) < 1) return 0;
    return Geo.turn(Geo.bearing(inFrom, inTo), Geo.bearing(outFrom, outTo)).round();
  }

  /// Direction of the route at [metres] from the start, in degrees clockwise from north.
  double bearingAt(double metres) {
    final at = metres.clamp(0.0, length - 1);
    return Geo.bearing(pointAt(at), pointAt(at + 1));
  }

  /// The same line ridden from its end to its start, ending at [destination]. Turns keep their
  /// place and swap sides; their texts named the street of the other direction, so they become
  /// plain ones.
  NavRoute reversed({String? destination}) => NavRoute(
    points: points.reversed.toList(),
    maneuvers: [
      for (final m in maneuvers.reversed)
        Maneuver(
          pointIndex: points.length - 1 - m.pointIndex,
          angle: -m.angle,
          text: Maneuver.plainText(-m.angle),
        ),
    ],
    destination: destination ?? this.destination,
  );

  /// The nearest position on the route to [p], among the segments [from] to [to] (exclusive).
  ({double distance, double along, int segment}) nearest(GeoPoint p, {int from = 0, int? to}) {
    var best = (distance: double.infinity, along: 0.0, segment: from);
    final end = to ?? points.length - 1;
    for (var i = from; i < end; i++) {
      final hit = Geo.project(p, points[i], points[i + 1]);
      if (hit.distance < best.distance) {
        best = (
          distance: hit.distance,
          along: _along[i] + (_along[i + 1] - _along[i]) * hit.fraction,
          segment: i,
        );
      }
    }
    return best;
  }
}
