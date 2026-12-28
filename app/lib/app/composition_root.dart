/// Where the app's long-lived objects are built and wired together: [AppServices].
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../alerts/alerts.dart';
import '../core/permissions.dart';
import '../core/settings.dart';
import '../halo/data/halo_link.dart';
import '../halo/data/halo_scan.dart';
import '../halo/data/halo_store.dart';
import '../halo/halo_controller.dart';
import '../nav/data/card_settings.dart';
import '../nav/data/daily_goal.dart';
import '../nav/data/location.dart';
import '../nav/data/recents.dart';
import '../nav/data/ride_store.dart';
import '../nav/data/route_library.dart';
import '../nav/data/routing_service.dart';
import '../nav/format.dart';
import '../nav/halo_port.dart';
import '../nav/nav_controller.dart';
import '../nav/nav_phase.dart';
import '../nav/ring_cards.dart';

/// Everything that lives as long as the app: the device, navigation, alerts and what is stored.
///
/// AppServices owns what it holds, also what a test hands to the constructor, and [dispose]
/// releases all of it. The running app never calls [dispose]: its objects live until Android
/// ends the process. Tests call it when they are done.
class AppServices {
  AppServices({
    required this.halo,
    required this.settings,
    required this.scanner,
    required this.permissions,
    required this.nav,
    this.recents,
    this.cards,
    this.goal,
    this.rides,
    this.routes,
    this.alerts,
    this.ringCards,
  });

  final HaloController halo;
  final AppSettings settings;
  final HaloScanner scanner;
  final PermissionGate permissions;
  final NavController nav;
  final Recents? recents;
  final CardSettings? cards;
  final DailyGoal? goal;
  final RideStore? rides;
  final RouteLibrary? routes;
  final AlertsController? alerts;

  /// Answers the halo's requests for card values. No screen reads it; it is held here so that
  /// it lives as long as the app.
  final RingCards? ringCards;

  /// The services of the running app, on Bluetooth, GPS and the phone's storage.
  static Future<AppServices> start() async {
    final store = await PrefsStore.open();
    final documents = await getApplicationDocumentsDirectory();
    final settings = AppSettings(store);
    final halo = HaloController(
      store: SecureHaloStore(),
      connector: BleHaloLink.connect,
      settings: settings,
      autoReconnect: true,
    );
    final port = ControllerPort(halo);
    final recents = Recents(store);
    final cards = CardSettings(store);
    final goal = DailyGoal(store);
    final rides = RideStore(Directory('${documents.path}/rides'));
    final routes = RouteLibrary(Directory('${documents.path}/routes'));
    final nav = NavController(
      halo: port,
      routing: RoutingService(),
      location: GeolocatorSource(),
      settings: settings,
      recents: recents,
      cards: cards,
      rides: rides,
      goal: goal,
    );
    final ringCards = RingCards(halo: port, settings: settings, cards: cards, nav: nav, goal: goal);
    final alerts = createAlerts(
      halo: halo,
      store: store,
      position: () => roughPosition(nav),
      turnSource: nav,
      nextTurnLine: () => nextTurnLine(nav, settings),
    );
    // None of these may hold up the first frame: a broken file or a denied permission only
    // leaves its own feature empty.
    unawaited(rides.load().catchError((Object e) => debugPrint('OpenHalo: rides.load failed: $e')));
    unawaited(
      routes.load().catchError((Object e) => debugPrint('OpenHalo: routes.load failed: $e')),
    );
    unawaited(
      alerts.start().catchError((Object e) => debugPrint('OpenHalo: alerts.start failed: $e')),
    );
    unawaited(halo.load());
    return AppServices(
      halo: halo,
      settings: settings,
      scanner: BleHaloScanner(),
      permissions: SystemPermissionGate(),
      nav: nav,
      recents: recents,
      cards: cards,
      goal: goal,
      rides: rides,
      routes: routes,
      alerts: alerts,
      ringCards: ringCards,
    );
  }

  /// Releases everything held here: first what listens to others (the card answerer, alerts,
  /// navigation), then the stores, settings, the scanner and last the device they listen to.
  void dispose() {
    ringCards?.dispose();
    alerts?.dispose();
    nav.dispose();
    recents?.dispose();
    cards?.dispose();
    goal?.dispose();
    rides?.dispose();
    routes?.dispose();
    scanner.dispose();
    settings.dispose();
    halo.dispose();
  }
}

/// Where the rider roughly is, for the rain forecast: the latest fix of [nav], or else the
/// phone's last known position. Never asks for a permission: a forecast is not worth a system
/// dialog out of nowhere.
Future<({double latitude, double longitude})?> roughPosition(NavController nav) async {
  final fix = nav.position;
  if (fix != null) return (latitude: fix.position.latitude, longitude: fix.position.longitude);
  final last = await nav.location.lastKnown();
  return last == null ? null : (latitude: last.latitude, longitude: last.longitude);
}

/// The line of the ongoing notification during a ride, or null when there is no ride.
String? nextTurnLine(NavController nav, AppSettings settings) {
  final update = nav.latest;
  if (nav.phase != NavPhase.riding || update == null) return null;
  final distance = formatDistance(update.distanceToNext, metric: settings.metric);
  final next = update.next;
  return next == null ? 'Destination in $distance' : '${next.text} in $distance';
}
