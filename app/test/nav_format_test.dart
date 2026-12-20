import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/nav/format.dart';

void main() {
  String distance(double metres, {bool metric = true}) =>
      formatDistance(metres, metric: metric).toString();

  test('distances: metres to the ten, then kilometres with a decimal', () {
    expect(distance(0), '0 m');
    expect(distance(7.4), '7 m');
    expect(distance(84), '80 m');
    expect(distance(650), '650 m');
    expect(distance(994), '990 m');
    expect(distance(996), '1.0 km');
    expect(distance(4234), '4.2 km');
    expect(distance(99940), '99.9 km');
    expect(distance(128400), '128 km');
    expect(distance(-5), '0 m');
    final parts = formatDistance(4234, metric: true);
    expect((parts.value, parts.unit), ('4.2', 'km'));
  });

  test('distances in feet and miles', () {
    expect(distance(2, metric: false), '7 ft');
    expect(distance(30, metric: false), '100 ft');
    expect(distance(150, metric: false), '490 ft');
    expect(distance(170, metric: false), '0.1 mi');
    expect(distance(4234, metric: false), '2.6 mi');
    expect(distance(200000, metric: false), '124 mi');
  });

  test('speeds and heights', () {
    expect(formatSpeed(5.4167, metric: true).toString(), '19.5 km/h');
    expect(formatSpeed(5.4167, metric: false).toString(), '12.1 mph');
    expect(formatSpeed(-1, metric: true).value, '0.0');
    expect(formatHeight(96.4, metric: true).toString(), '96 m');
    expect(formatHeight(96.4, metric: false).toString(), '316 ft');
  });

  test('durations as a stopwatch and as a plan', () {
    expect(formatDuration(const Duration(minutes: 38, seconds: 12)), '38:12');
    expect(formatDuration(const Duration(seconds: 5)), '0:05');
    expect(formatDuration(const Duration(hours: 1, minutes: 2, seconds: 5)), '1:02:05');
    expect(formatDuration(const Duration(seconds: -3)), '0:00');
    expect(formatMinutes(const Duration(minutes: 16, seconds: 20)), '16 min');
    expect(formatMinutes(const Duration(seconds: 20)), '1 min');
    expect(formatMinutes(const Duration(minutes: 65)), '1 h 05');
  });

  test('clock in both styles', () {
    expect(formatClock(DateTime(2026, 12, 17, 18, 4), is24h: true), '18:04');
    expect(formatClock(DateTime(2026, 12, 17, 18, 4), is24h: false), '6:04 pm');
    expect(formatClock(DateTime(2026, 12, 17, 0, 30), is24h: false), '12:30 am');
    expect(formatClock(DateTime(2026, 12, 17, 12, 0), is24h: false), '12:00 pm');
    expect(formatClock(DateTime(2026, 12, 17, 7, 5), is24h: true), '07:05');
  });

  test('time spans as a figure and a unit', () {
    String span(Duration d, {bool rounded = true}) {
      final q = formatTimeSpan(d, rounded: rounded);
      return '${q.value}|${q.unit}';
    }

    // A planned route: rounded, at least a minute.
    expect(span(const Duration(minutes: 16, seconds: 30)), '17|min');
    expect(span(const Duration(seconds: 20)), '1|min');
    expect(span(const Duration(minutes: 59, seconds: 40)), '1:00|h');
    expect(span(const Duration(hours: 1, minutes: 5)), '1:05|h');
    // Time already ridden: whole minutes, from zero.
    expect(span(const Duration(seconds: 50), rounded: false), '0|min');
    expect(span(const Duration(minutes: 16, seconds: 59), rounded: false), '16|min');
    expect(span(const Duration(hours: 2, minutes: 7, seconds: 30), rounded: false), '2:07|h');
  });

  test('clock without am or pm, as the device shows it', () {
    expect(formatClock(DateTime(2026, 12, 17, 18, 4), is24h: false, meridiem: false), '6:04');
    expect(formatClock(DateTime(2026, 12, 17, 0, 30), is24h: false, meridiem: false), '12:30');
    expect(formatClock(DateTime(2026, 12, 17, 7, 5), is24h: true, meridiem: false), '07:05');
  });

  test('compass points', () {
    expect(compassPoint(0), 'North');
    expect(compassPoint(45), 'North-east');
    expect(compassPoint(200), 'South');
    expect(compassPoint(350), 'North');
    expect(compassPoint(-90), 'West');
  });
}
