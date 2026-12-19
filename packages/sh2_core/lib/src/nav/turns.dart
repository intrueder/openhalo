import 'geo.dart';
import 'route.dart';

/// Turns a recorded or drawn line, such as a GPX track, into a route with its turns.
///
/// The line is first reduced to the points that shape it, within [tolerance] metres: a recorded
/// track wobbles by a few metres, and every wobble would otherwise look like a bend. A point of
/// the reduced line is a turn when the route changes direction by [minimumAngle] degrees or more
/// around it; of several such points within [mergeWithin] metres, only the sharpest is kept, as
/// they draw one rounded corner.
NavRoute routeFromLine(
  List<GeoPoint> line, {
  required String destination,
  double tolerance = 4,
  int minimumAngle = 40,
  double mergeWithin = 25,
}) {
  final points = simplifyLine(line, tolerance);
  if (points.length < 2) throw ArgumentError('a route needs at least two different points');
  final bare = NavRoute(points: points, maneuvers: const [], destination: destination);
  final maneuvers = <Maneuver>[];
  for (var i = 1; i < points.length - 1; i++) {
    final angle = bare.angleAt(i);
    if (angle.abs() < minimumAngle) continue;
    final turn = Maneuver(pointIndex: i, angle: angle, text: Maneuver.plainText(angle));
    final previous = maneuvers.lastOrNull;
    if (previous != null && bare.along(i) - bare.along(previous.pointIndex) < mergeWithin) {
      if (angle.abs() > previous.angle.abs()) maneuvers.last = turn;
    } else {
      maneuvers.add(turn);
    }
  }
  return NavRoute(points: points, maneuvers: maneuvers, destination: destination);
}

/// The points of [line] that shape it: dropping the others moves the line by less than
/// [tolerance] metres (Douglas-Peucker). Repeated points are dropped too.
List<GeoPoint> simplifyLine(List<GeoPoint> line, double tolerance) {
  if (line.length < 3) return _distinct(line);
  final keep = List<bool>.filled(line.length, false);
  keep[0] = keep[line.length - 1] = true;
  final spans = [(0, line.length - 1)];
  while (spans.isNotEmpty) {
    final (first, last) = spans.removeLast();
    var worst = 0.0, index = -1;
    for (var i = first + 1; i < last; i++) {
      final d = Geo.project(line[i], line[first], line[last]).distance;
      if (d > worst) {
        worst = d;
        index = i;
      }
    }
    if (index >= 0 && worst > tolerance) {
      keep[index] = true;
      spans
        ..add((first, index))
        ..add((index, last));
    }
  }
  return _distinct([
    for (var i = 0; i < line.length; i++)
      if (keep[i]) line[i],
  ]);
}

List<GeoPoint> _distinct(List<GeoPoint> points) {
  final out = <GeoPoint>[];
  for (final p in points) {
    if (out.isEmpty || Geo.distance(out.last, p) >= 0.5) out.add(p);
  }
  return out;
}
