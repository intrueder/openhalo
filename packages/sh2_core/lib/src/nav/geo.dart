import 'dart:math';

/// A position in degrees (WGS 84).
class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);
  final double latitude;
  final double longitude;

  @override
  String toString() => '($latitude, $longitude)';
}

abstract final class Geo {
  static const _earthRadius = 6371000.0;
  static double _rad(double degrees) => degrees * pi / 180;

  /// Great-circle distance in metres.
  static double distance(GeoPoint a, GeoPoint b) {
    final dLat = _rad(b.latitude - a.latitude);
    final dLon = _rad(b.longitude - a.longitude);
    final h =
        pow(sin(dLat / 2), 2) +
        cos(_rad(a.latitude)) * cos(_rad(b.latitude)) * pow(sin(dLon / 2), 2);
    return 2 * _earthRadius * asin(min(1, sqrt(h)));
  }

  /// Initial bearing from [a] to [b] in degrees, 0 to 360, clockwise from north.
  static double bearing(GeoPoint a, GeoPoint b) {
    final lat1 = _rad(a.latitude), lat2 = _rad(b.latitude);
    final dLon = _rad(b.longitude - a.longitude);
    final y = sin(dLon) * cos(lat2);
    final x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon);
    return (atan2(y, x) * 180 / pi + 360) % 360;
  }

  /// The turn from bearing [from] to bearing [to], in degrees from -180 to 180; positive is right.
  static double turn(double from, double to) {
    final d = (to - from) % 360;
    return d > 180 ? d - 360 : d;
  }

  /// Circular mean of bearings in degrees.
  static double meanBearing(Iterable<double> bearings) {
    var x = 0.0, y = 0.0;
    for (final b in bearings) {
      x += cos(_rad(b));
      y += sin(_rad(b));
    }
    return (atan2(y, x) * 180 / pi + 360) % 360;
  }

  /// Projects [p] on the segment [a]-[b]. Returns the distance to the segment in metres and the
  /// fraction along it, 0 at [a] and 1 at [b]. Accurate for segments up to a few kilometres.
  static ({double distance, double fraction}) project(GeoPoint p, GeoPoint a, GeoPoint b) {
    // Local flat coordinates in metres around p.
    final kx = _rad(1) * _earthRadius * cos(_rad(p.latitude));
    final ky = _rad(1) * _earthRadius;
    final ax = (a.longitude - p.longitude) * kx, ay = (a.latitude - p.latitude) * ky;
    final bx = (b.longitude - p.longitude) * kx, by = (b.latitude - p.latitude) * ky;
    final dx = bx - ax, dy = by - ay;
    final length2 = dx * dx + dy * dy;
    final t = length2 == 0 ? 0.0 : (-(ax * dx + ay * dy) / length2).clamp(0.0, 1.0);
    final cx = ax + t * dx, cy = ay + t * dy;
    return (distance: sqrt(cx * cx + cy * cy), fraction: t);
  }

  /// The point at [fraction] of the way from [a] to [b].
  static GeoPoint interpolate(GeoPoint a, GeoPoint b, double fraction) => GeoPoint(
    a.latitude + (b.latitude - a.latitude) * fraction,
    a.longitude + (b.longitude - a.longitude) * fraction,
  );
}
