import 'geo.dart';
import 'guidance.dart';

/// The rider's direction of travel, from the GPS alone: the device has no usable compass and the
/// phone's one points wherever the pocket does.
class HeadingTracker {
  /// Below this speed in m/s the course reported by the GPS is noise.
  static const courseSpeed = 2.0;

  GpsFix? _last;
  final _bearings = <double>[];

  /// Degrees clockwise from north; null until the rider has moved.
  double? get heading => _bearings.length < 2 ? null : Geo.meanBearing(_bearings);

  void add(GpsFix fix) {
    final last = _last;
    _last = fix;
    final course = fix.course;
    if (course != null && (fix.speed ?? 0) >= courseSpeed && fix.accuracy < 35) {
      _sample(course);
    } else if (last != null) {
      // Positions closer than the GPS noise give a random bearing: wait for the next one.
      if (Geo.distance(last.position, fix.position) < 4) {
        _last = last;
      } else if (fix.accuracy < 35 && last.accuracy < 35) {
        _sample(Geo.bearing(last.position, fix.position));
      }
    }
  }

  void _sample(double bearing) {
    _bearings.add(bearing);
    if (_bearings.length > 3) _bearings.removeAt(0);
  }
}
