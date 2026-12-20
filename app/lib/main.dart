import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';

import 'alerts/alerts.dart';
import 'app_scope.dart';
import 'halo_controller.dart';
import 'halo_link.dart';
import 'halo_scan.dart';
import 'halo_store.dart';
import 'nav/card_settings.dart';
import 'nav/daily_goal.dart';
import 'nav/format.dart';
import 'nav/halo_port.dart';
import 'nav/location.dart';
import 'nav/nav_controller.dart';
import 'nav/recents.dart';
import 'nav/ride_store.dart';
import 'nav/ring_cards.dart';
import 'nav/route_library.dart';
import 'nav/routing.dart';
import 'permissions.dart';
import 'screens/alerts/alerts_screen.dart';
import 'screens/cards/ring_cards_screen.dart';
import 'screens/destination/destination_screen.dart';
import 'screens/goal/daily_goal_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/pairing/pairing_flow.dart';
import 'screens/ride/ride_screen.dart';
import 'screens/routes/routes_screen.dart';
import 'settings.dart';
import 'ui/halo.dart';
import 'ui/tokens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  runApp(OpenHaloApp(services: await AppServices.start()));
}

/// Everything that lives as long as the app: the device, navigation, alerts and what is stored.
class AppServices {
  AppServices({
    required this.halo,
    required this.settings,
    required this.scanner,
    required this.permissions,
    required this.nav,
    this.alerts,
    this.extras = const {},
    this.keepAlive = const [],
  });

  final HaloController halo;
  final AppSettings settings;
  final HaloScanner scanner;
  final PermissionGate permissions;
  final NavController nav;
  final AlertsController? alerts;

  /// Feature controllers that screens read from the [AppScope], by type.
  final Map<Type, Object> extras;

  /// Objects no screen reads but that must not be collected, like the answerer of card requests.
  final List<Object> keepAlive;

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
      position: () => _roughPosition(nav),
      turnSource: nav,
      nextTurnLine: () => _nextTurnLine(nav, settings),
    );
    // None of these may hold up the first frame: a broken file or a denied permission only
    // leaves its own feature empty.
    unawaited(rides.load().catchError((Object _) {}));
    unawaited(routes.load().catchError((Object _) {}));
    unawaited(alerts.start().catchError((Object _) {}));
    unawaited(halo.load());
    return AppServices(
      halo: halo,
      settings: settings,
      scanner: BleHaloScanner(),
      permissions: SystemPermissionGate(),
      nav: nav,
      alerts: alerts,
      extras: {
        NavController: nav,
        Recents: recents,
        CardSettings: cards,
        DailyGoal: goal,
        RideStore: rides,
        RouteLibrary: routes,
        AlertsController: alerts,
      },
      keepAlive: [ringCards],
    );
  }
}

/// Where the rider roughly is, for the rain forecast. Never asks for a permission: a forecast
/// is not worth a system dialog out of nowhere.
Future<({double latitude, double longitude})?> _roughPosition(NavController nav) async {
  final fix = nav.position;
  if (fix != null) return (latitude: fix.position.latitude, longitude: fix.position.longitude);
  try {
    final permission = await Geolocator.checkPermission();
    if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) {
      return null;
    }
    final last = await Geolocator.getLastKnownPosition();
    return last == null ? null : (latitude: last.latitude, longitude: last.longitude);
  } on Object {
    return null;
  }
}

/// The line of the ongoing notification during a ride, or null when there is no ride.
String? _nextTurnLine(NavController nav, AppSettings settings) {
  final update = nav.latest;
  if (nav.phase != NavPhase.riding || update == null) return null;
  final distance = formatDistance(update.distanceToNext, metric: settings.metric);
  final next = update.next;
  return next == null ? 'Destination in $distance' : '${next.text} in $distance';
}

/// The names under which screens open each other without importing each other.
final Map<String, WidgetBuilder> appLinks = {
  'destination': (_) => const DestinationScreen(),
  'ride': (_) => const RideScreen(),
  'routes': (_) => const RoutesScreen(),
  'dailyGoal': (_) => const DailyGoalScreen(),
  'alerts': (_) => const AlertsScreen(),
  'ringCards': (_) => const RingCardsScreen(),
};

class OpenHaloApp extends StatefulWidget {
  const OpenHaloApp({super.key, required this.services, this.links});

  final AppServices services;

  /// Replaces [appLinks] in tests.
  final Map<String, WidgetBuilder>? links;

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
      extras: _s.extras,
      links: widget.links ?? appLinks,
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
