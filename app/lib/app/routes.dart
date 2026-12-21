/// The screens that one feature opens from another, by name, and the [BuildContext] calls
/// that open them. A screen opens another feature's screen with `context.open(AppRoute.map)`
/// and never imports it; the app layer decides which widget each name builds.
library;

import 'package:flutter/material.dart';

import '../app_scope.dart';

/// A screen that a feature opens from another feature. None of them takes arguments: each
/// reads what it shows from the [AppScope]. Screens that need arguments (a route's detail by
/// id, the preview with a clock) are opened only from their own feature, by constructor.
enum AppRoute {
  /// "Where to?", the search for a destination.
  destination,

  /// The riding screen.
  ride,

  /// The saved routes.
  routes,

  /// The daily goal.
  dailyGoal,

  /// Rain, calls and messages on the halo.
  alerts,

  /// The cards on the halo's ring.
  ringCards,

  /// Settings.
  settings,

  /// The map, with the chosen place and the route to it.
  map,

  /// The other ways to the chosen place.
  routeOptions,
}

/// Opens the screens of [AppRoute] through the table in the [AppScope].
extension AppNavigation on BuildContext {
  /// Whether this app has a screen for [route]. Tests leave out the screens they do not need.
  bool canOpen(AppRoute route) => AppScope.of(this).screens.containsKey(route);

  /// Pushes the screen of [route]; completes when it is popped.
  Future<T?> open<T extends Object?>(AppRoute route) =>
      Navigator.of(this).push(MaterialPageRoute<T>(builder: _builder(route)));

  /// Pushes the screen of [route] right above the first one, Home, closing everything between.
  Future<T?> openOverHome<T extends Object?>(AppRoute route) => Navigator.of(
    this,
  ).pushAndRemoveUntil(MaterialPageRoute<T>(builder: _builder(route)), (r) => r.isFirst);

  WidgetBuilder _builder(AppRoute route) =>
      AppScope.of(this).screens[route] ??
      (throw StateError('This app has no screen for $route; check canOpen first.'));
}
