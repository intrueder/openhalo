import 'package:sh2_core/sh2_core.dart';

import '../models/place.dart';
import 'json_http.dart';

/// Place search on Photon (photon.komoot.io), a free service with fair-use limits. The search
/// text and the position go there.
class PhotonClient {
  PhotonClient(this._http);

  final JsonHttp _http;

  Future<List<Place>> search(String query, {GeoPoint? near}) async {
    final uri = Uri.https('photon.komoot.io', '/api', {
      'q': query,
      'limit': '8',
      if (near != null) 'lat': '${near.latitude}',
      if (near != null) 'lon': '${near.longitude}',
    });
    return parsePhoton(await _http.get(uri, 'Place search'));
  }

  /// The named place nearest to [point]; null when there is none.
  Future<Place?> reverse(GeoPoint point) async {
    final uri = Uri.https('photon.komoot.io', '/reverse', {
      'lat': '${point.latitude}',
      'lon': '${point.longitude}',
    });
    return parsePhoton(await _http.get(uri, 'Address lookup')).firstOrNull;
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
