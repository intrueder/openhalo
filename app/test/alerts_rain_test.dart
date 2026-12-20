import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openhalo/alerts/rain.dart';

/// A reply of Open-Meteo, shortened to what the request asks for. The first slot ended at
/// [slotZero]; rain falls in the slots that end 45 and 60 minutes later.
const sample = '''
{"latitude":45.52,"longitude":-73.58,"generationtime_ms":0.03,"utc_offset_seconds":0,"timezone":"GMT",
"timezone_abbreviation":"GMT","elevation":50.0,"minutely_15_units":{"time":"unixtime","precipitation":"mm"},
"minutely_15":{"time":[1766000700,1766001600,1766002500,1766003400,1766004300,1766005200,1766006100,1766007000],
"precipitation":[0.00,0.00,0.00,0.30,0.80,0.10,null,0.00]}}''';

final slotZero = DateTime.fromMillisecondsSinceEpoch(1766000700 * 1000, isUtc: true);

/// A forecast whose slots end 5, 20, 35… minutes after [now].
RainForecast forecast(DateTime now, List<double> millimetres) => RainForecast([
  for (final (i, mm) in millimetres.indexed)
    (end: now.add(Duration(minutes: 5 + 15 * i)), millimetres: mm),
]);

void main() {
  final now = slotZero.add(const Duration(minutes: 5));

  test('reads a reply and skips slots without a value', () {
    final forecast = RainForecast.parse(sample)!;
    expect(forecast.slots, hasLength(7));
    expect(forecast.slots.first.end, slotZero);
    expect(forecast.slots[3].millimetres, 0.3);
  });

  test('a reply that is not a forecast gives null', () {
    expect(
      RainForecast.parse('{"error":true,"reason":"Latitude must be in range of -90 to 90"}'),
      isNull,
    );
    expect(RainForecast.parse('{"minutely_15":{"time":[],"precipitation":[]}}'), isNull);
    expect(RainForecast.parse('<html>'), isNull);
  });

  test('finds when the rain starts, how long it lasts and how hard it is', () {
    // The slot that ends 45 minutes after slot zero starts 25 minutes from now.
    final outlook = RainForecast.parse(sample)!.outlook(now)!;
    expect(outlook.minutes, 25);
    expect(outlook.lastsMinutes, 30);
    expect(outlook.intensity, RainIntensity.moderate);
  });

  test('rounds the wait up to 5 minutes', () {
    expect(RainForecast.parse(sample)!.outlook(now.add(const Duration(minutes: 3)))!.minutes, 25);
    expect(RainForecast.parse(sample)!.outlook(now.add(const Duration(minutes: 6)))!.minutes, 20);
  });

  test('dry, drizzle, raining now and rain beyond the hour', () {
    expect(forecast(now, [0, 0, 0, 0]).outlook(now), isNull);
    expect(forecast(now, [0.1, 0.1]).outlook(now), isNull);
    expect(forecast(now, [0.5, 0]).outlook(now)!.minutes, 0);
    expect(forecast(now, [0, 0, 0.2]).outlook(now)!.intensity, RainIntensity.light);
    expect(forecast(now, [0, 0, 0, 0, 2.5]).outlook(now)!.intensity, RainIntensity.heavy);
    // The fifth slot starts in 50 minutes, the sixth in 65.
    expect(forecast(now, [0, 0, 0, 0, 1.2]).outlook(now)!.minutes, 50);
    expect(forecast(now, [0, 0, 0, 0, 0, 1.2]).outlook(now), isNull);
    // Slots that are over do not count.
    expect(forecast(now, [1.2, 0]).outlook(now.add(const Duration(minutes: 10))), isNull);
  });

  test('alerts once per spell, and again only after a dry forecast and 45 minutes', () {
    final watch = RainWatch();
    DateTime at(int minutes) => now.add(Duration(minutes: minutes));
    expect(watch.shouldAlert(null, at(0)), isFalse);
    expect(watch.shouldAlert(25, at(0)), isTrue);
    expect(watch.shouldAlert(15, at(10)), isFalse);
    expect(watch.shouldAlert(0, at(25)), isFalse);
    // Dry too soon after the alert: the next rain is still the same spell.
    expect(watch.shouldAlert(null, at(40)), isFalse);
    expect(watch.shouldAlert(30, at(41)), isFalse);
    expect(watch.shouldAlert(null, at(45)), isFalse);
    expect(watch.shouldAlert(30, at(46)), isTrue);
  });

  test('rain that already falls gives no alert, also not when it goes on', () {
    final watch = RainWatch();
    expect(watch.shouldAlert(0, now), isFalse);
    expect(watch.shouldAlert(5, now.add(const Duration(minutes: 1))), isFalse);
    expect(watch.shouldAlert(null, now.add(const Duration(minutes: 2))), isFalse);
    expect(watch.shouldAlert(20, now.add(const Duration(minutes: 3))), isTrue);
  });

  test('asks Open-Meteo with the position rounded to two decimals', () async {
    late Uri asked;
    final client = OpenMeteoClient(
      MockClient((request) async {
        asked = request.url;
        return http.Response(sample, 200);
      }),
    );
    final forecast = await client.forecast(latitude: 45.52319, longitude: -73.58172);
    expect(
      asked.toString(),
      'https://api.open-meteo.com/v1/forecast?latitude=45.52&longitude=-73.58'
      '&minutely_15=precipitation&forecast_minutely_15=8&timeformat=unixtime',
    );
    expect(forecast!.outlook(now)!.minutes, 25);
  });

  test('a failed request gives null', () async {
    final busy = OpenMeteoClient(MockClient((_) async => http.Response('busy', 503)));
    final offline = OpenMeteoClient(MockClient((_) => throw http.ClientException('offline')));
    expect(await busy.forecast(latitude: 1, longitude: 2), isNull);
    expect(await offline.forecast(latitude: 1, longitude: 2), isNull);
  });
}
