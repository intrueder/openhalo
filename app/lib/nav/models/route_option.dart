import 'package:sh2_core/sh2_core.dart';

/// One way to the destination.
class RouteOption {
  const RouteOption({required this.route, required this.time, this.profile});

  final NavRoute route;

  /// Riding time as the routing service estimates it.
  final Duration time;

  /// Heights along the route; null until, or unless, the service gave them.
  final ElevationProfile? profile;

  /// Metres.
  double get distance => route.length;

  /// Metres climbed; null without a [profile].
  double? get climb => profile?.climb;
  int get turns => route.maneuvers.length;

  RouteOption withProfile(ElevationProfile? profile) =>
      RouteOption(route: route, time: time, profile: profile);
}

/// What sets one option apart from the others, for a word next to it.
enum RouteTrait { fastest, shortest, flattest }

/// The traits of each of [options], in the same order. With a single option there is nothing to
/// compare, and an option that is not the best at anything has no trait.
List<Set<RouteTrait>> routeTraits(List<RouteOption> options) {
  final traits = [for (final _ in options) <RouteTrait>{}];
  if (options.length < 2) return traits;
  int best(num Function(RouteOption) of) {
    var index = 0;
    for (var i = 1; i < options.length; i++) {
      if (of(options[i]) < of(options[index])) index = i;
    }
    return index;
  }

  traits[best((o) => o.time.inSeconds)].add(RouteTrait.fastest);
  traits[best((o) => o.distance)].add(RouteTrait.shortest);
  if (options.every((o) => o.climb != null)) traits[best((o) => o.climb!)].add(RouteTrait.flattest);
  return traits;
}
