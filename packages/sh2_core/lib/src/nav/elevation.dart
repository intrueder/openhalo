import 'dart:math';

/// Height above sea level at a distance from the start of a route, both in metres.
class ElevationSample {
  const ElevationSample(this.distance, this.elevation);
  final double distance;
  final double elevation;
}

/// The heights along a route.
class ElevationProfile {
  ElevationProfile(List<ElevationSample> samples) : samples = List.unmodifiable(samples) {
    if (samples.length < 2) throw ArgumentError('a profile needs at least two samples');
  }

  /// From `[distance, elevation, distance, elevation, ...]`, as [toJson] writes it.
  factory ElevationProfile.fromJson(List<dynamic> json) => ElevationProfile([
        for (var i = 0; i + 1 < json.length; i += 2)
          ElevationSample((json[i] as num).toDouble(), (json[i + 1] as num).toDouble()),
      ]);

  final List<ElevationSample> samples;

  /// Metres climbed over the whole profile.
  late final double climb = climbOf(samples.map((s) => s.elevation));

  late final ElevationSample lowest = samples.reduce((a, b) => b.elevation < a.elevation ? b : a);
  late final ElevationSample highest = samples.reduce((a, b) => b.elevation > a.elevation ? b : a);

  /// At most [count] samples, evenly picked, for a chart.
  ElevationProfile thinned(int count) {
    if (samples.length <= count || count < 2) return this;
    final step = (samples.length - 1) / (count - 1);
    return ElevationProfile([for (var i = 0; i < count; i++) samples[(i * step).round()]]);
  }

  List<num> toJson() => [
        for (final s in samples) ...[s.distance.round(), (s.elevation * 10).round() / 10],
      ];

  /// The sum of the rises in [elevations]. A rise only counts once it exceeds [threshold]
  /// metres, so that the noise of a GPS or of a terrain model does not add up to a mountain.
  static double climbOf(Iterable<double> elevations, {double threshold = 3}) {
    final tracker = ClimbTracker(threshold: threshold);
    elevations.forEach(tracker.add);
    return tracker.climb;
  }
}

/// Adds up rises as heights arrive one by one; see [ElevationProfile.climbOf].
class ClimbTracker {
  ClimbTracker({this.threshold = 3});

  final double threshold;
  double climb = 0;
  double? _reference;

  void add(double elevation) {
    final reference = _reference;
    if (reference == null) {
      _reference = elevation;
    } else if (elevation >= reference + threshold) {
      climb += elevation - reference;
      _reference = elevation;
    } else {
      _reference = min(reference, elevation);
    }
  }
}
