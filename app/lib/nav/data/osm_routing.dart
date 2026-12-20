import 'package:http/http.dart' as http;
import 'package:sh2_core/sh2_core.dart';

import '../models/place.dart';
import '../models/riding_style.dart';
import '../models/route_option.dart';
import 'json_http.dart';
import 'photon_client.dart';
import 'routing_service.dart';
import 'valhalla_client.dart';

/// Place search on Photon and bicycle routing on Valhalla, both public OpenStreetMap services.
class OsmRouting implements RoutingService {
  OsmRouting({http.Client? client}) : this._(JsonHttp(client ?? http.Client()));

  OsmRouting._(JsonHttp http) : _photon = PhotonClient(http), _valhalla = ValhallaClient(http);

  final PhotonClient _photon;
  final ValhallaClient _valhalla;

  @override
  Future<List<Place>> search(String query, {GeoPoint? near}) => _photon.search(query, near: near);

  @override
  Future<Place?> reverse(GeoPoint point) => _photon.reverse(point);

  @override
  Future<List<RouteOption>> options(
    GeoPoint from,
    Place to, {
    RidingStyle style = RidingStyle.city,
    int alternatives = 2,
  }) => _valhalla.options(from, to, style: style, alternatives: alternatives);

  @override
  Future<ElevationProfile?> elevation(NavRoute route) => _valhalla.elevation(route);
}
