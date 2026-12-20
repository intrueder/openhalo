import 'dart:convert';

import 'package:http/http.dart' as http;

import 'alerts_platform.dart';

enum RainIntensity { light, moderate, heavy }

/// The next spell of rain in a forecast.
class RainOutlook {
  const RainOutlook({required this.minutes, required this.lastsMinutes, required this.intensity});

  /// Until it starts, rounded up to 5; 0 when it rains now.
  final int minutes;

  /// Length of the spell in steps of 15. A spell that runs to the end of the forecast is longer.
  final int lastsMinutes;
  final RainIntensity intensity;
}

/// Open-Meteo's 15-minute precipitation. Each time is the end of its 15 minutes, and the list
/// starts with a slot that is already over.
class RainForecast {
  RainForecast(this.slots);

  /// Reads a reply asked with `timeformat=unixtime`. Null when it is not a forecast, such as an
  /// API error.
  static RainForecast? parse(String json) {
    try {
      final minutely =
          (jsonDecode(json) as Map<String, dynamic>)['minutely_15'] as Map<String, dynamic>;
      final times = minutely['time'] as List;
      final amounts = minutely['precipitation'] as List;
      final slots = [
        for (var i = 0; i < times.length && i < amounts.length; i++)
          if (amounts[i] case final num mm)
            (
              end: DateTime.fromMillisecondsSinceEpoch((times[i] as int) * 1000, isUtc: true),
              millimetres: mm.toDouble(),
            ),
      ];
      return slots.isEmpty ? null : RainForecast(slots);
    } on Object {
      return null;
    }
  }

  static const slotLength = Duration(minutes: 15);

  /// Per slot. Less is drizzle at most.
  static const threshold = 0.2;

  final List<({DateTime end, double millimetres})> slots;

  /// The first rain that starts within [window] of [now]; null when it stays dry that long.
  RainOutlook? outlook(DateTime now, {Duration window = const Duration(minutes: 60)}) {
    final first = slots.indexWhere((s) => s.end.isAfter(now) && s.millimetres >= threshold);
    if (first < 0) return null;
    final wait = slots[first].end.difference(now) - slotLength;
    if (wait > window) return null;
    final spell = slots.skip(first).takeWhile((s) => s.millimetres >= threshold).toList();
    final peak = spell.map((s) => s.millimetres).reduce((a, b) => a > b ? a : b);
    return RainOutlook(
      minutes: wait <= Duration.zero ? 0 : (wait.inSeconds / 300).ceil() * 5,
      lastsMinutes: spell.length * slotLength.inMinutes,
      // 2.5 and 7.6 mm an hour, the usual limits, for a quarter of an hour.
      intensity: peak < 0.65
          ? RainIntensity.light
          : (peak < 1.9 ? RainIntensity.moderate : RainIntensity.heavy),
    );
  }
}

/// One alert per spell of rain: the next one needs a dry forecast, at least [quiet] after the
/// last alert.
class RainWatch {
  RainWatch({this.quiet = const Duration(minutes: 45)});

  final Duration quiet;
  bool _armed = true;
  DateTime? _lastAlert;

  /// Takes [RainOutlook.minutes], or null for a dry forecast. True means: alert the rider now.
  bool shouldAlert(int? minutes, DateTime now) {
    if (minutes == null) {
      final last = _lastAlert;
      if (last == null || now.difference(last) >= quiet) _armed = true;
      return false;
    }
    if (!_armed) return false;
    _armed = false;
    // Rain that already falls needs no alert, but it is the same spell when it goes on.
    if (minutes == 0) return false;
    _lastAlert = now;
    return true;
  }
}

/// Forecasts from Open-Meteo: free, no key, no account.
class OpenMeteoClient implements WeatherClient {
  OpenMeteoClient(this._http);

  final http.Client _http;

  /// The position goes out with two decimals, about 1 km: enough for a forecast, and all that
  /// Open-Meteo should know.
  static Uri uriFor({required double latitude, required double longitude}) =>
      Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': latitude.toStringAsFixed(2),
        'longitude': longitude.toStringAsFixed(2),
        'minutely_15': 'precipitation',
        'forecast_minutely_15': '8',
        'timeformat': 'unixtime',
      });

  @override
  Future<RainForecast?> forecast({required double latitude, required double longitude}) async {
    try {
      final reply = await _http
          .get(uriFor(latitude: latitude, longitude: longitude))
          .timeout(const Duration(seconds: 15));
      return reply.statusCode == 200 ? RainForecast.parse(reply.body) : null;
    } on Object {
      return null;
    }
  }
}
