import 'package:sh2_core/sh2_core.dart';
import 'package:xml/xml.dart';

class GpxException implements Exception {
  GpxException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The line of a GPX file, as it was written.
class GpxTrack {
  GpxTrack({required this.name, required List<GeoPoint> points, required List<double?> elevations})
    : points = List.unmodifiable(points),
      elevations = List.unmodifiable(elevations);

  final String name;
  final List<GeoPoint> points;

  /// The height of each of [points], where the file gives it.
  final List<double?> elevations;

  /// The route to follow: the line reduced to its shape, with a turn at each corner.
  NavRoute toRoute() {
    try {
      return routeFromLine(points, destination: name);
    } on ArgumentError {
      throw GpxException('This route is a single spot: there is nothing to follow.');
    }
  }

  /// The heights along the line; null when the file has fewer than two.
  ElevationProfile? get profile {
    final samples = <ElevationSample>[];
    var along = 0.0;
    for (var i = 0; i < points.length; i++) {
      if (i > 0) along += Geo.distance(points[i - 1], points[i]);
      final elevation = elevations[i];
      if (elevation != null) samples.add(ElevationSample(along, elevation));
    }
    return samples.length < 2 ? null : ElevationProfile(samples);
  }
}

/// Reads the line of a GPX file: its tracks, all segments joined; without any, its routes;
/// without any, its waypoints. [fallbackName] names a file that does not name itself.
GpxTrack parseGpx(String text, {String fallbackName = 'Route'}) {
  final XmlDocument document;
  try {
    document = XmlDocument.parse(text);
  } on XmlException {
    throw GpxException('This file is not a GPX file.');
  }
  // Matched by local name: some writers prefix every element with a namespace.
  Iterable<XmlElement> all(String name) =>
      document.descendantElements.where((e) => e.name.local == name);
  final root = document.rootElement;
  if (root.name.local != 'gpx') throw GpxException('This file is not a GPX file.');

  final points = <GeoPoint>[];
  final elevations = <double?>[];
  for (final kind in const ['trkpt', 'rtept', 'wpt']) {
    for (final e in all(kind)) {
      final lat = double.tryParse(e.getAttribute('lat') ?? ''),
          lon = double.tryParse(e.getAttribute('lon') ?? '');
      if (lat == null || lon == null || lat.abs() > 90 || lon.abs() > 180) continue;
      points.add(GeoPoint(lat, lon));
      elevations.add(double.tryParse(_child(e, 'ele')?.innerText.trim() ?? ''));
    }
    if (points.length >= 2) break;
    points.clear();
    elevations.clear();
  }
  if (points.length < 2) throw GpxException('This GPX file has no track to follow.');

  String? nameIn(String parent) =>
      all(parent).map((e) => _child(e, 'name')?.innerText.trim()).nonNulls.firstOrNull;
  final name = [
    nameIn('trk'),
    nameIn('rte'),
    nameIn('metadata'),
  ].nonNulls.where((n) => n.isNotEmpty).firstOrNull;
  return GpxTrack(name: name ?? fallbackName, points: points, elevations: elevations);
}

XmlElement? _child(XmlElement parent, String name) =>
    parent.childElements.where((e) => e.name.local == name).firstOrNull;

/// Writes a line as a GPX track, to share a ride with other apps.
String writeGpx(String name, List<GeoPoint> points, {DateTime? time}) {
  final builder = XmlBuilder()..processing('xml', 'version="1.0" encoding="UTF-8"');
  builder.element(
    'gpx',
    attributes: {
      'version': '1.1',
      'creator': 'OpenHalo',
      'xmlns': 'http://www.topografix.com/GPX/1/1',
    },
    nest: () {
      builder.element(
        'metadata',
        nest: () {
          builder.element('name', nest: name);
          if (time != null) builder.element('time', nest: time.toUtc().toIso8601String());
        },
      );
      builder.element(
        'trk',
        nest: () {
          builder.element('name', nest: name);
          builder.element(
            'trkseg',
            nest: () {
              for (final p in points) {
                builder.element(
                  'trkpt',
                  attributes: {
                    'lat': p.latitude.toStringAsFixed(6),
                    'lon': p.longitude.toStringAsFixed(6),
                  },
                );
              }
            },
          );
        },
      );
    },
  );
  return builder.buildDocument().toXmlString();
}
