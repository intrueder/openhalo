/// A number and its unit, apart, as screens set them in different sizes.
class Quantity {
  const Quantity(this.value, this.unit);
  final String value;
  final String unit;

  @override
  String toString() => '$value $unit';
}

const _metresPerMile = 1609.344;
const _feetPerMetre = 3.2808399;

/// Metres, or feet, to the nearest ten while near; then kilometres, or miles, with one decimal
/// up to a hundred.
Quantity formatDistance(double metres, {required bool metric}) {
  final positive = metres < 0 ? 0.0 : metres;
  final large = positive / (metric ? 1000 : _metresPerMile);
  // Metres up to 1 km; feet up to a tenth of a mile, beyond which they stop meaning much.
  if (metric ? positive < 995 : large < 0.1) {
    final small = metric ? positive : positive * _feetPerMetre;
    return Quantity(
      '${small < 10 ? small.round() : (small / 10).round() * 10}',
      metric ? 'm' : 'ft',
    );
  }
  return Quantity(
    large < 99.95 ? large.toStringAsFixed(1) : '${large.round()}',
    metric ? 'km' : 'mi',
  );
}

/// Kilometres or miles per hour with one decimal, from metres per second.
Quantity formatSpeed(double metresPerSecond, {required bool metric}) {
  final speed =
      (metresPerSecond < 0 ? 0 : metresPerSecond) * 3600 / (metric ? 1000 : _metresPerMile);
  return Quantity(speed.toStringAsFixed(1), metric ? 'km/h' : 'mph');
}

/// A height or a climb in whole metres or feet.
Quantity formatHeight(double metres, {required bool metric}) =>
    Quantity('${(metric ? metres : metres * _feetPerMetre).round()}', metric ? 'm' : 'ft');

/// A stopwatch reading: `38:12`, and `1:02:05` from an hour on.
String formatDuration(Duration duration) {
  final seconds = duration.isNegative ? 0 : duration.inSeconds;
  final h = seconds ~/ 3600, m = seconds % 3600 ~/ 60, s = seconds % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// A length of time to plan with: `16 min`, `1 h 05`. Anything under a minute is `1 min`.
String formatMinutes(Duration duration) {
  final minutes = duration.inSeconds <= 60 ? 1 : (duration.inSeconds / 60).round();
  return minutes < 60
      ? '$minutes min'
      : '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}';
}

/// The time of day: `18:42`, or `6:42 pm`.
String formatClock(DateTime time, {required bool is24h}) {
  final minute = time.minute.toString().padLeft(2, '0');
  if (is24h) return '${time.hour.toString().padLeft(2, '0')}:$minute';
  return '${time.hour % 12 == 0 ? 12 : time.hour % 12}:$minute ${time.hour < 12 ? 'am' : 'pm'}';
}

/// The compass point of a bearing in degrees: `North-east` for 45.
String compassPoint(double bearing) {
  const points = [
    'North',
    'North-east',
    'East',
    'South-east',
    'South',
    'South-west',
    'West',
    'North-west',
  ];
  return points[((bearing % 360 + 360) % 360 / 45).round() % 8];
}
