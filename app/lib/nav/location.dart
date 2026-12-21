import 'package:geolocator/geolocator.dart';
import 'package:sh2_core/sh2_core.dart';

class LocationException implements Exception {
  LocationException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The phone's position.
abstract interface class LocationSource {
  Future<GpsFix> current();

  /// About one position per second, also with the screen off.
  Stream<GpsFix> positions();

  /// The last position the phone knows, or null. Never asks for a permission: without one it
  /// answers null.
  Future<GeoPoint?> lastKnown();
}

class GeolocatorSource implements LocationSource {
  Future<void> _ensureAllowed() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw LocationException('Location is turned off on this phone.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw LocationException('OpenHalo needs the location permission to navigate.');
    }
  }

  static GpsFix _fix(Position p) => GpsFix(
    GeoPoint(p.latitude, p.longitude),
    accuracy: p.accuracy,
    // The plugin reports 0 for a height or a speed accuracy it does not have.
    altitude: p.altitudeAccuracy > 0 || p.altitude != 0 ? p.altitude : null,
    speed: p.speedAccuracy > 0 || p.speed > 0 ? p.speed : null,
    course: p.heading,
    time: p.timestamp,
  );

  @override
  Future<GpsFix> current() async {
    await _ensureAllowed();
    try {
      return _fix(
        await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 20),
          ),
        ),
      );
    } on Object {
      throw LocationException('Could not get a GPS position. Try again outdoors.');
    }
  }

  @override
  Stream<GpsFix> positions() async* {
    await _ensureAllowed();
    yield* Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        intervalDuration: const Duration(seconds: 1),
        // The notification keeps the position coming while the phone is in a pocket.
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'OpenHalo is following your ride',
          notificationText: 'Your SmartHalo shows the way.',
          enableWakeLock: true,
        ),
      ),
    ).map(_fix);
  }

  @override
  Future<GeoPoint?> lastKnown() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) {
        return null;
      }
      final last = await Geolocator.getLastKnownPosition();
      return last == null ? null : GeoPoint(last.latitude, last.longitude);
    } on Object {
      return null;
    }
  }
}
