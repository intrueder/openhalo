/// The app's root widget, [OpenHaloApp], and [appScreens], the table that turns each
/// [AppRoute] into its screen.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../halo/halo_connection.dart' show HaloPhase;
import '../nav/nav_phase.dart';
import '../ui/core/halo/halo_widgets.dart';
import '../ui/core/theme/tokens.dart';
import '../ui/features/alerts/views/alerts_screen.dart';
import '../ui/features/cards/views/ring_cards_screen.dart';
import '../ui/features/destination/views/destination_screen.dart';
import '../ui/features/destination/views/route_options_screen.dart';
import '../ui/features/goal/views/daily_goal_screen.dart';
import '../ui/features/home/views/home_screen.dart';
import '../ui/features/map/views/map_screen.dart';
import '../ui/features/pairing/views/pairing_flow.dart';
import '../ui/features/ride/views/ride_screen.dart';
import '../ui/features/routes/views/routes_screen.dart';
import '../ui/features/settings/views/settings_screen.dart';
import 'app_scope.dart';
import 'composition_root.dart';
import 'routes.dart';

/// The screen of each [AppRoute] in the running app.
final Map<AppRoute, WidgetBuilder> appScreens = {
  AppRoute.destination: (_) => const DestinationScreen(),
  AppRoute.ride: (_) => const RideScreen(),
  AppRoute.routes: (_) => const RoutesScreen(),
  AppRoute.dailyGoal: (_) => const DailyGoalScreen(),
  AppRoute.alerts: (_) => const AlertsScreen(),
  AppRoute.ringCards: (_) => const RingCardsScreen(),
  AppRoute.settings: (_) => const SettingsScreen(),
  AppRoute.map: (_) => const MapScreen(),
  AppRoute.routeOptions: (_) => const RouteOptionsScreen(),
};

class OpenHaloApp extends StatefulWidget {
  const OpenHaloApp({super.key, required this.services, this.screens});

  final AppServices services;

  /// Replaces [appScreens] in tests.
  final Map<AppRoute, WidgetBuilder>? screens;

  @override
  State<OpenHaloApp> createState() => _OpenHaloAppState();
}

class _OpenHaloAppState extends State<OpenHaloApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  late bool _atHome = _homeNow;

  AppServices get _s => widget.services;

  /// Home needs a device that answers; everything before that is the pairing flow's.
  bool get _homeNow => _s.halo.phase == HaloPhase.ready && !_s.halo.justPaired;

  bool get _riding => _s.nav.phase == NavPhase.riding || _s.nav.phase == NavPhase.arrived;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _s.halo.addListener(_onHalo);
  }

  @override
  void dispose() {
    _s.halo.removeListener(_onHalo);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onHalo() {
    if (_homeNow == _atHome) return;
    _atHome = _homeNow;
    // Screens above Home talk to a device that is gone, so they close. The ride screen stays:
    // the ride goes on by GPS and it shows the lost connection itself.
    if (!_atHome && !_riding) _navigator.currentState?.popUntil((route) => route.isFirst);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Permissions are changed in Android's settings, outside the app.
    if (state == AppLifecycleState.resumed) unawaited(_s.alerts?.refreshPermissions());
  }

  @override
  Widget build(BuildContext context) {
    final settings = _s.settings;
    return AppScope(
      halo: _s.halo,
      settings: settings,
      scanner: _s.scanner,
      permissions: _s.permissions,
      nav: _s.nav,
      recents: _s.recents,
      cards: _s.cards,
      goal: _s.goal,
      rides: _s.rides,
      routes: _s.routes,
      alerts: _s.alerts,
      screens: widget.screens ?? appScreens,
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => MaterialApp(
          title: 'OpenHalo',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigator,
          theme: ohTheme(Oh.bright),
          darkTheme: ohTheme(Oh.dark),
          themeMode: settings.themeMode,
          builder: (context, child) {
            final light = Theme.of(context).brightness == Brightness.light;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: (light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light).copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
              child: HaloStage(child: child!),
            );
          },
          home: ListenableBuilder(
            listenable: _s.halo,
            // No cross-fade: two pages at once would mean two slots for the one halo, which
            // makes the move between them by itself.
            builder: (context, _) => _homeNow ? const HomeScreen() : const PairingFlow(),
          ),
        ),
      ),
    );
  }
}
