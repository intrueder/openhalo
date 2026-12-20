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
