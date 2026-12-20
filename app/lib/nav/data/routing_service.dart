import 'package:http/http.dart' as http;
import 'package:sh2_core/sh2_core.dart';

import '../models/place.dart';
import '../models/riding_style.dart';
import '../models/route_option.dart';
import 'osm_routing.dart';

class RoutingException implements Exception {
  RoutingException(this.message, {this.offline = false});
  final String message;

  /// No answer at all: the phone is most likely offline, and trying again later can work.
  final bool offline;

  @override
  String toString() => message;
}

/// Place search and bicycle routing.
abstract interface class RoutingService {
  /// The public OpenStreetMap services; see [OsmRouting].
  factory RoutingService({http.Client? client}) = OsmRouting;

  Future<List<Place>> search(String query, {GeoPoint? near});

  /// The named place nearest to [point], to describe a pin dropped on the map; null when there
  /// is none.
  Future<Place?> reverse(GeoPoint point);

  /// The best route for [style] first, then up to [alternatives] other ways. Heights are not
  /// included: see [elevation].
  Future<List<RouteOption>> options(
    GeoPoint from,
    Place to, {
    RidingStyle style = RidingStyle.city,
    int alternatives = 2,
  });

  /// The heights along [route]; null when the service does not answer or does not know them.
  /// The route is still good without.
  Future<ElevationProfile?> elevation(NavRoute route);
}

extension BestRoute on RoutingService {
  /// The best route for [style].
  Future<NavRoute> route(GeoPoint from, Place to, {RidingStyle style = RidingStyle.city}) async =>
      (await options(from, to, style: style, alternatives: 0)).first.route;
}
