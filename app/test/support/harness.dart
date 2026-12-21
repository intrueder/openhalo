// Shared by the widget tests: the real fonts, a simulated SmartHalo, and golden images.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/alerts/alerts_controller.dart';
import 'package:openhalo/app/app_scope.dart';
import 'package:openhalo/app/routes.dart';
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/halo/data/halo_scan.dart';
import 'package:openhalo/halo/data/halo_store.dart';
import 'package:openhalo/halo/halo_controller.dart';
import 'package:openhalo/nav/data/card_settings.dart';
import 'package:openhalo/nav/data/daily_goal.dart';
import 'package:openhalo/nav/data/map_tiles.dart';
import 'package:openhalo/nav/data/recents.dart';
import 'package:openhalo/nav/data/route_library.dart';
import 'package:openhalo/nav/nav_controller.dart';
import 'package:openhalo/ui/core/halo/halo_widgets.dart';
import 'package:openhalo/ui/core/theme/tokens.dart';
import 'package:openhalo/ui/features/destination/views/route_options_screen.dart';
import 'package:openhalo/ui/features/map/views/map_screen.dart';
import 'package:openhalo/ui/features/settings/views/settings_screen.dart';
import 'package:sh2_core/simulator.dart';

import 'fakes.dart';
import 'goldens.dart';

export 'fakes.dart';

/// Loads the app's two typefaces, so text renders as on a phone instead of as boxes.
Future<void> loadAppFonts() async {
  Future<ByteData> read(String path) async => ByteData.sublistView(await File(path).readAsBytes());
  await (FontLoader(Oh.sans)..addFont(read('assets/fonts/InstrumentSans.ttf'))).load();
  await (FontLoader(Oh.numerals)
        ..addFont(read('assets/fonts/BarlowSemiCondensed-Medium.ttf'))
        ..addFont(read('assets/fonts/BarlowSemiCondensed-SemiBold.ttf')))
      .load();
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/sdks/flutter';
  final material = '$root/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final name in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
    roboto.addFont(read('$material/$name'));
  }
  await roboto.load();
}

/// Everything a screen needs, on a simulated device.
class Harness {
  Harness({
    String devicePassword = '',
    SavedHalo? saved,
    AppSettings? settings,
    HaloScanner? scanner,
  }) : device = MockDevice(password: devicePassword)
         ..battery = 82
         ..temperature = 14
         ..pluggedIn = false
         ..lightOn = false,
       store = TransientHaloStore()..halo = saved,
       settings = settings ?? AppSettings(MemoryStore()),
       scanner = scanner ?? FakeHaloScanner() {
    halo = HaloController(
      store: store,
      connector: (id) async => MockLink(device),
      settings: this.settings,
    );
  }

  /// A device that is already paired and whose password the app knows.
  factory Harness.paired({
    String name = 'Commuter',
    bool alarmArmed = false,
    String tapCode = '',
  }) => Harness(
    devicePassword: 'p' * 32,
    saved: SavedHalo(
      id: 'D4:36:39:AA:10:02',
      name: name,
      password: 'p' * 32,
      alarmArmed: alarmArmed,
      tapCode: tapCode,
    ),
  );

  final MockDevice device;
  final TransientHaloStore store;
  final AppSettings settings;
  final HaloScanner scanner;
  final permissions = FakePermissionGate();
  late final HaloController halo;

  /// Feature controllers a test wants in the [AppScope].
  NavController? nav;
  Recents? recents;
  CardSettings? cards;
  DailyGoal? goal;
  RouteLibrary? routes;
  AlertsController? alerts;
  MapTiles? mapTiles;

  /// The screens other screens can open. Settings, the map and the route options are always
  /// there; a test adds the others (destination, ride, routes, …) it needs.
  final screens = <AppRoute, WidgetBuilder>{
    AppRoute.settings: (_) => const SettingsScreen(),
    AppRoute.map: (_) => const MapScreen(),
    AppRoute.routeOptions: (_) => const RouteOptionsScreen(),
  };

  /// Runs real asynchronous work, such as a command to the simulated device, then one frame.
  Future<void> run(WidgetTester tester, Future<void> Function() action) async {
    await tester.runAsync(() async {
      await action();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
  }

  /// Shows [screen] on a 412 by 915 phone, the size the layout is drawn for. The halo animates for ever,
  /// so tests advance time with [settle], never with pumpAndSettle.
  Future<void> show(WidgetTester tester, Widget screen, {bool light = false}) async {
    tester.view.physicalSize = const Size(824, 1830);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        halo: halo,
        settings: settings,
        scanner: scanner,
        permissions: permissions,
        nav: nav,
        recents: recents,
        cards: cards,
        goal: goal,
        routes: routes,
        alerts: alerts,
        mapTiles: mapTiles,
        screens: screens,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ohTheme(light ? Oh.bright : Oh.dark),
          builder: (context, child) => HaloStage(child: child!),
          home: screen,
        ),
      ),
    );
    await settle(tester);
  }

  /// Lets springs and fades finish: one second in small steps.
  Future<void> settle(WidgetTester tester, [Duration time = const Duration(seconds: 1)]) async {
    for (var elapsed = Duration.zero; elapsed < time; elapsed += const Duration(milliseconds: 50)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Compares the screen with its golden image, when a goldens folder is given (see goldens.dart).
  Future<void> shoot(WidgetTester tester, String name) => shootScreen(tester, name);

  void dispose() => halo.dispose();
}
