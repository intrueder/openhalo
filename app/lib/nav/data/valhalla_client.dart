import 'package:sh2_core/sh2_core.dart';

import '../models/place.dart';
import '../models/riding_style.dart';
import '../models/route_option.dart';
import 'json_http.dart';
import 'routing_service.dart';

/// Bicycle routes and heights from the Valhalla server of FOSSGIS (valhalla1.openstreetmap.de),
/// a free service with fair-use limits. Start and destination, and the route's line for its
/// heights, go there.
class ValhallaClient {
  ValhallaClient(this._http);

  final JsonHttp _http;

  /// The best route for [style] first, then up to [alternatives] other ways.
  Future<List<RouteOption>> options(
    GeoPoint from,
    Place to, {
    RidingStyle style = RidingStyle.city,
    int alternatives = 2,
  }) async {
    final json = await _post('/route', {
      'locations': [
        {'lat': from.latitude, 'lon': from.longitude},
        {'lat': to.position.latitude, 'lon': to.position.longitude},
      ],
      'costing': 'bicycle',
      'costing_options': {'bicycle': style.costing},
      'units': 'kilometers',
      if (alternatives > 0) 'alternates': alternatives,
    }, 'Routing');
    return parseValhallaOptions(json, to.name);
  }

  /// The heights along [route], about every 50 m; null when the service does not answer or
  /// does not know them.
  Future<ElevationProfile?> elevation(NavRoute route) async {
    final count = (route.length / 50).ceil().clamp(2, 300) + 1;
    final step = route.length / (count - 1);
    final shape = [for (var i = 0; i < count; i++) route.pointAt(i * step)];
    try {
      final json = await _post('/height', {
        'shape': [
          for (final p in shape) {'lat': p.latitude, 'lon': p.longitude},
        ],
        'range': true,
      }, 'Elevation');
      return parseHeights(json, step);
    } on RoutingException {
      return null;
    }
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, String what) =>
      _http.post(Uri.https('valhalla1.openstreetmap.de', path), body, what);
}

/// Decodes an encoded polyline with 6 decimal digits, as Valhalla returns it.
List<GeoPoint> decodePolyline(String encoded) {
  final points = <GeoPoint>[];
  var index = 0, lat = 0, lon = 0;
  int next() {
    var result = 0, shift = 0, byte = 0;
    do {
      byte = encoded.codeUnitAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20);
    return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
  }

  while (index < encoded.length) {
    lat += next();
    lon += next();
    points.add(GeoPoint(lat / 1e6, lon / 1e6));
  }
  return points;
}

/// Builds the profile from a Valhalla `/height` response with `range`: pairs of distance and
/// height, one per point sent, [step] metres apart along the route. Points over water or outside
/// the terrain data come without a height and are left out. Null when too little is known.
ElevationProfile? parseHeights(Map<String, dynamic> json, double step) {
  final pairs = json['range_height'];
  if (pairs is! List) return null;
  final samples = <ElevationSample>[];
  for (var i = 0; i < pairs.length; i++) {
    final pair = pairs[i];
    if (pair is List && pair.length >= 2 && pair[1] is num) {
      samples.add(ElevationSample(i * step, (pair[1] as num).toDouble()));
    }
  }
  return samples.length < 2 ? null : ElevationProfile(samples);
}

/// The routes of a Valhalla `/route` response: the main one, then its alternates.
List<RouteOption> parseValhallaOptions(Map<String, dynamic> json, String destination) {
  final trips = [
    json,
    for (final alternate in (json['alternates'] as List? ?? const []))
      if (alternate is Map<String, dynamic>) alternate,
  ];
  return [
    for (final trip in trips)
      RouteOption(
        route: parseValhalla(trip, destination),
        time: switch (trip) {
          {'trip': {'summary': {'time': final num seconds}}} => Duration(seconds: seconds.round()),
          _ => Duration.zero,
        },
      ),
  ];
}

/// Builds a route from a Valhalla `/route` response. Turn angles are measured on the route's
/// line; Valhalla's manoeuvres say where the turns are and which street follows.
NavRoute parseValhalla(Map<String, dynamic> json, String destination) {
  final leg = switch (json) {
    {'trip': {'legs': [final Map<String, dynamic> leg, ...]}} => leg,
    _ => throw RoutingException('Routing failed: the answer has no route.'),
  };
  final points = decodePolyline(leg['shape'] as String);
  if (points.length < 2) throw RoutingException('Routing failed: the route is empty.');
  final line = NavRoute(points: points, maneuvers: const [], destination: destination);

  const destinationTypes = {4, 5, 6};
  const turnTypes = {9, 10, 11, 12, 13, 14, 15, 16};
  const roundaboutEnter = 26, roundaboutExit = 27;
  final steps = (leg['maneuvers'] as List).cast<Map<String, dynamic>>();
  final maneuvers = <Maneuver>[];
  for (var i = 1; i < steps.length; i++) {
    final step = steps[i];
    final type = step['type'] as int;
    final index = step['begin_shape_index'] as int;
    if (destinationTypes.contains(type) || type == roundaboutExit) continue;
    final street = (step['street_names'] as List?)?.cast<String>().firstOrNull;
    if (type == roundaboutEnter) {
      // One instruction for the whole roundabout: the net change of direction, entry to exit.
      final exitIndex = (step['end_shape_index'] as int).clamp(index, points.length - 1);
      final after = i + 1 < steps.length ? steps[i + 1] : null;
      final exitStreet = (after?['street_names'] as List?)?.cast<String>().firstOrNull;
      final count = step['roundabout_exit_count'];
      maneuvers.add(
        Maneuver(
          pointIndex: index,
          angle: _directionChange(line, line.along(index), line.along(exitIndex)),
          text: ['Exit${count == null ? '' : ' $count'}', ?exitStreet].join(' · '),
        ),
      );
      continue;
    }
    final angle = line.angleAt(index);
    // Street name changes and gentle bends are not announced.
    if (angle.abs() < (turnTypes.contains(type) ? 15 : 30)) continue;
    maneuvers.add(
      Maneuver(pointIndex: index, angle: angle, text: street ?? Maneuver.plainText(angle)),
    );
  }
  return NavRoute(points: points, maneuvers: maneuvers, destination: destination);
}

/// Change of the route's direction between a little before [from] and a little after [to],
/// both in metres along the route.
int _directionChange(NavRoute route, double from, double to) {
  final a = route.pointAt(from - 20), b = route.pointAt(from - 8);
  final c = route.pointAt(to + 8), d = route.pointAt(to + 20);
  if (Geo.distance(a, b) < 1 || Geo.distance(c, d) < 1) return 0;
  return Geo.turn(Geo.bearing(a, b), Geo.bearing(c, d)).round();
}
