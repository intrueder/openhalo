import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:sh2_core/sh2_core.dart';

/// A search result.
class Place {
  const Place({required this.name, required this.detail, required this.position});

  factory Place.fromJson(Map<String, dynamic> json) => Place(
    name: json['name'] as String,
    detail: json['detail'] as String? ?? '',
    position: GeoPoint((json['lat'] as num).toDouble(), (json['lon'] as num).toDouble()),
  );

  final String name;

  /// Town and country, to tell places of the same name apart.
  final String detail;
  final GeoPoint position;

  /// Whether [other] is the same place: the same name within a few metres.
  bool sameAs(Place other) => name == other.name && Geo.distance(position, other.position) < 30;

  Map<String, dynamic> toJson() => {
    'name': name,
    'detail': detail,
    'lat': position.latitude,
    'lon': position.longitude,
  };
}

class RoutingException implements Exception {
  RoutingException(this.message, {this.offline = false});
  final String message;

  /// No answer at all: the phone is most likely offline, and trying again later can work.
  final bool offline;

  @override
  String toString() => message;
}

/// How the rider likes to ride; it shapes the route.
enum RidingStyle {
  /// Bike lanes and quiet streets, on any bike.
  city('Hybrid', useRoads: 0.2, useHills: 0.3, avoidBadSurfaces: 0.5),

  /// The direct way on paved roads, hills included.
  road('Road', useRoads: 0.8, useHills: 0.6, avoidBadSurfaces: 0.9),

  /// Paths and tracks, away from traffic, whatever the surface.
  trails('Mountain', useRoads: 0.1, useHills: 0.8, avoidBadSurfaces: 0);

  const RidingStyle(
    this.bicycleType, {
    required this.useRoads,
    required this.useHills,
    required this.avoidBadSurfaces,
  });

  final String bicycleType;
  final double useRoads;
  final double useHills;
  final double avoidBadSurfaces;

  /// Valhalla's `costing_options.bicycle`.
  Map<String, dynamic> get costing => {
    'bicycle_type': bicycleType,
    'use_roads': useRoads,
    'use_hills': useHills,
    'avoid_bad_surfaces': avoidBadSurfaces,
  };
}

/// One way to the destination.
class RouteOption {
  const RouteOption({required this.route, required this.time, this.profile});

  final NavRoute route;

  /// Riding time as the routing service estimates it.
  final Duration time;

  /// Heights along the route; null until, or unless, the service gave them.
  final ElevationProfile? profile;

  /// Metres.
  double get distance => route.length;

  /// Metres climbed; null without a [profile].
  double? get climb => profile?.climb;
  int get turns => route.maneuvers.length;

  RouteOption withProfile(ElevationProfile? profile) =>
      RouteOption(route: route, time: time, profile: profile);
}

/// What sets one option apart from the others, for a word next to it.
enum RouteTrait { fastest, shortest, flattest }

/// The traits of each of [options], in the same order. With a single option there is nothing to
/// compare, and an option that is not the best at anything has no trait.
List<Set<RouteTrait>> routeTraits(List<RouteOption> options) {
  final traits = [for (final _ in options) <RouteTrait>{}];
  if (options.length < 2) return traits;
  int best(num Function(RouteOption) of) {
    var index = 0;
    for (var i = 1; i < options.length; i++) {
      if (of(options[i]) < of(options[index])) index = i;
    }
    return index;
  }

  traits[best((o) => o.time.inSeconds)].add(RouteTrait.fastest);
  traits[best((o) => o.distance)].add(RouteTrait.shortest);
  if (options.every((o) => o.climb != null)) traits[best((o) => o.climb!)].add(RouteTrait.flattest);
  return traits;
}

/// Place search and bicycle routing over public OpenStreetMap services.
///
/// The search text and the position go to Photon (photon.komoot.io); start and destination, and
/// the route's line for its heights, go to the Valhalla server of FOSSGIS
/// (valhalla1.openstreetmap.de). Both are free services with fair-use limits.
class RoutingService {
  RoutingService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _headers = {'User-Agent': 'OpenHalo/0.1 (community SmartHalo app)'};
  static const _timeout = Duration(seconds: 20);

  Future<List<Place>> search(String query, {GeoPoint? near}) async {
    final uri = Uri.https('photon.komoot.io', '/api', {
      'q': query,
      'limit': '8',
      if (near != null) 'lat': '${near.latitude}',
      if (near != null) 'lon': '${near.longitude}',
    });
    return parsePhoton(await _getJson(() => _client.get(uri, headers: _headers), 'Place search'));
  }

  /// The named place nearest to [point], to describe a pin dropped on the map; null when there
  /// is none.
  Future<Place?> reverse(GeoPoint point) async {
    final uri = Uri.https('photon.komoot.io', '/reverse', {
      'lat': '${point.latitude}',
      'lon': '${point.longitude}',
    });
    return parsePhoton(
      await _getJson(() => _client.get(uri, headers: _headers), 'Place search'),
    ).firstOrNull;
  }

  /// The best route for [style].
  Future<NavRoute> route(GeoPoint from, Place to, {RidingStyle style = RidingStyle.city}) async =>
      (await options(from, to, style: style, alternatives: 0)).first.route;

  /// The best route for [style] first, then up to [alternatives] other ways. Heights are not
  /// included: see [elevation].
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
  /// does not know them. The route is still good without.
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
      _getJson(
        () => _client.post(
          Uri.https('valhalla1.openstreetmap.de', path),
          headers: {..._headers, 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        ),
        what,
      );

  Future<Map<String, dynamic>> _getJson(
    Future<http.Response> Function() request,
    String what,
  ) async {
    final http.Response response;
    try {
      response = await request().timeout(_timeout);
    } on Object {
      throw RoutingException(
        '$what failed: no answer from the server. Check the internet connection.',
        offline: true,
      );
    }
    Object? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      json = null;
    }
    if (json is Map<String, dynamic>) {
      // Valhalla explains refusals, such as "No path could be found", in the body.
      if (json['error'] is String) throw RoutingException('$what failed: ${json['error']}');
      if (response.statusCode == 200) return json;
    }
    throw RoutingException('$what failed: the server answered ${response.statusCode}.');
  }
}

List<Place> parsePhoton(Map<String, dynamic> json) {
  final places = <Place>[];
  for (final feature in (json['features'] as List? ?? const [])) {
    // A feature without a point cannot be offered as a place, so it is skipped.
    if (feature is! Map<String, dynamic>) continue;
    if (feature['geometry'] case {'coordinates': [final num lon, final num lat, ...]}) {
      final p = feature['properties'] as Map<String, dynamic>? ?? const {};
      final street = [p['street'], p['housenumber']].whereType<String>().join(' ');
      final name = p['name'] as String? ?? (street.isEmpty ? null : street);
      if (name == null) continue;
      places.add(
        Place(
          name: name,
          detail: [
            if (p['name'] != null && street.isNotEmpty) street,
            p['city'],
            p['country'],
          ].whereType<String>().join(', '),
          position: GeoPoint(lat.toDouble(), lon.toDouble()),
        ),
      );
    }
  }
  return places;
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
