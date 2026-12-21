import 'package:flutter/widgets.dart';

import 'alerts/alerts_controller.dart';
import 'app/routes.dart';
import 'halo_controller.dart';
import 'halo_scan.dart';
import 'nav/card_settings.dart';
import 'nav/daily_goal.dart';
import 'nav/nav_controller.dart';
import 'nav/recents.dart';
import 'nav/ride_store.dart';
import 'nav/route_library.dart';
import 'permissions.dart';
import 'screens/map/map_tiles.dart';
import 'settings.dart';

/// Gives every screen the app's long-lived objects. Read it with `AppScope.of(context)`.
///
/// The app gives every field. A test gives only what the screen under test reads, so the
/// feature controllers are nullable: a screen that cannot work without one reads it with `!`
/// (with the reason next to it), and a screen that does without one checks for null.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.halo,
    required this.settings,
    required this.scanner,
    required this.permissions,
    this.nav,
    this.recents,
    this.cards,
    this.goal,
    this.rides,
    this.routes,
    this.alerts,
    this.mapTiles,
    this.screens = const {},
    required super.child,
  });

  final HaloController halo;
  final AppSettings settings;
  final HaloScanner scanner;
  final PermissionGate permissions;

  /// Navigation: places, routes and the ride.
  final NavController? nav;

  /// The last destinations; the screens fall back to [NavController.recents].
  final Recents? recents;

  /// Which cards the halo's ring shows.
  final CardSettings? cards;

  /// The daily goal and the progress towards it.
  final DailyGoal? goal;

  /// The rides kept on the phone.
  final RideStore? rides;

  /// The saved routes. Without it the screens that lead to them leave that way out.
  final RouteLibrary? routes;

  /// Rain, calls and messages on the halo.
  final AlertsController? alerts;

  /// Where the map's pictures come from; OpenStreetMap when not given.
  final MapTiles? mapTiles;

  /// The screen of each [AppRoute], so that a screen can open another feature's without
  /// importing it. Open them with `context.open` (see app/routes.dart).
  final Map<AppRoute, WidgetBuilder> screens;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      halo != oldWidget.halo ||
      settings != oldWidget.settings ||
      scanner != oldWidget.scanner ||
      permissions != oldWidget.permissions ||
      nav != oldWidget.nav ||
      recents != oldWidget.recents ||
      cards != oldWidget.cards ||
      goal != oldWidget.goal ||
      rides != oldWidget.rides ||
      routes != oldWidget.routes ||
      alerts != oldWidget.alerts ||
      mapTiles != oldWidget.mapTiles ||
      screens != oldWidget.screens;
}
