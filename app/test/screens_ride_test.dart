// The riding screen in each of its states, and the summary, on a simulated ride.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/alerts/alerts_controller.dart';
import 'package:openhalo/alerts/alerts_platform.dart';
import 'package:openhalo/alerts/rain.dart';
import 'package:openhalo/halo_controller.dart';
import 'package:openhalo/nav/daily_goal.dart';
import 'package:openhalo/nav/nav_controller.dart';
import 'package:openhalo/nav/routing.dart';
import 'package:openhalo/screens/ride/ride_screen.dart';
import 'package:openhalo/screens/ride/ride_summary_screen.dart';
import 'package:openhalo/settings.dart';
import 'package:openhalo/ui/halo.dart';
import 'package:openhalo/ui/tokens.dart';
import 'package:openhalo/ui/widgets.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/harness.dart';
import 'support/nav_fakes.dart';

class _AlertsDevice extends ChangeNotifier implements AlertsDevice {
  final sent = <Uint8List>[];

  @override
  bool connected = true;
  @override
  String name = 'Commuter';
  @override
  int? batteryPercent = 82;
  @override
  bool lightOn = false;
  @override
  Stream<Uint8List> get events => const Stream.empty();
  @override
  Future<void> send(Iterable<Uint8List> commands) async => sent.addAll(commands);
  @override
  Future<void> setLight(bool on) async {}
}

class _Phone implements PhonePlatform {
  @override
  Stream<CallState> callStates() => const Stream.empty();
}

class _Notifications implements NotificationPlatform {
  @override
  Future<bool> accessGranted() async => false;
  @override
  Future<void> openAccessSettings() async {}
  @override
  Future<List<InstalledApp>> launchableApps() async => const [];
  @override
  Stream<PostedNotification> posted() => const Stream.empty();
}

class _Notifier implements LocalNotifier {
  @override
  Future<void> init({required VoidCallback onToggleLight}) async {}
  @override
  Future<void> showOngoing({
    required String title,
    required String body,
    required String actionLabel,
  }) async {}
  @override
  Future<void> cancelOngoing() async {}
  @override
  Future<void> showLowBattery({required String title, required String body}) async {}
  @override
  Future<void> cancelLowBattery() async {}
}

class _Weather implements WeatherClient {
  RainForecast? reply;

  @override
  Future<RainForecast?> forecast({required double latitude, required double longitude}) async =>
      reply;
}

class _Permissions implements AlertPermissions {
  @override
  Future<bool> phoneGranted() async => true;
  @override
  Future<bool> requestPhone() async => true;
  @override
  Future<bool> notificationsGranted() async => true;
  @override
  Future<bool> requestNotifications() async => true;
}

/// A ride on fakes: the test feeds it positions and looks at the screen.
class Rig {
  Rig(this.h) {
    nav = NavController(
      halo: port,
      routing: routing,
      location: location,
      settings: h.settings,
      goal: DailyGoal(MemoryStore(), clock: () => now),
      clock: () => now,
    );
    h.extras[NavController] = nav;
  }

  final Harness h;
  final port = FakeHalo();
  final location = FakeLocation();
  final routing = FakeRouting();
  final weather = _Weather();
  DateTime now = DateTime(2026, 12, 17, 18, 4);
  late final NavController nav;
  AlertsController? alerts;

  /// A position [east] and [north] metres from where the ride starts, [seconds] after the last.
  Future<void> fix(WidgetTester tester, double east, double north, {int seconds = 10}) async {
    now = now.add(Duration(seconds: seconds));
    location.fixes.add(GpsFix(at(east, north), time: now));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
  }

  /// Chooses [place] and starts on the first route to it: east, then a right turn south.
  Future<void> rideTo(WidgetTester tester, Place place) async {
    unawaited(nav.choose(place));
    await tester.pump();
    unawaited(nav.startRide());
    await tester.pump();
    expect(nav.phase, NavPhase.riding);
  }

  /// Rain alerts, still off, with a forecast of light rain that starts in 12 minutes.
  Future<void> forecastRain(WidgetTester tester) async {
    alerts = AlertsController(
      device: _AlertsDevice(),
      store: MemoryStore(),
      phone: _Phone(),
      notifications: _Notifications(),
      notifier: _Notifier(),
      weather: weather,
      permissions: _Permissions(),
      position: () async => (latitude: 46.0, longitude: 7.0),
      now: () => now,
    );
    h.extras[AlertsController] = alerts!;
    weather.reply = RainForecast([
      (end: now.add(const Duration(minutes: 12)), millimetres: 0),
      (end: now.add(const Duration(minutes: 27)), millimetres: 0.4),
      (end: now.add(const Duration(minutes: 42)), millimetres: 0),
    ]);
  }

  bool _disposed = false;

  /// Also at the end of a test whose controllers still hold timers: those are checked before
  /// the tear-downs run.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    nav.dispose();
    alerts?.dispose();
    h.dispose();
  }
}

/// Stands in for Home: the riding screen is opened from it and must come back to it.
class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) => OhPage(
    child: GestureDetector(
      onTap: () =>
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RideScreen())),
      child: const Text('Home'),
    ),
  );
}

RideSummary sampleRide() {
  // A sample line: a staircase to the north-east.
  const corners = [
    (0.0, 0.0),
    (0.0, 2500.0),
    (1250.0, 2500.0),
    (1250.0, 5000.0),
    (2500.0, 5000.0),
    (2500.0, 6900.0),
  ];
  return RideSummary(
    title: 'Marché Jean-Talon',
    kind: RideKind.route,
    start: DateTime(2026, 12, 17, 18, 4),
    end: DateTime(2026, 12, 17, 18, 42),
    metrics: const RideMetrics(
      distance: 12400,
      elapsed: Duration(minutes: 38, seconds: 30),
      moving: Duration(minutes: 38, seconds: 12),
      maxSpeed: 9.5,
      climb: 96,
    ),
    trace: [
      for (final (east, north) in corners)
        at(east * 0.95 + north * 0.31, north * 0.95 - east * 0.31),
    ],
  );
}

void main() {
  setUpAll(loadAppFonts);

  const market = 'Marché Jean-Talon';

  Finder rich(String text) => find.textContaining(text, findRichText: true);
  HaloScene scene(WidgetTester tester) => tester.widget<HaloSlot>(find.byType(HaloSlot)).scene;

  /// A paired, connected halo and a ride controller. [start] begins the ride before the screen
  /// opens; with [fromHome] the screen is pushed from a stand-in for Home.
  Future<Rig> open(
    WidgetTester tester, {
    required Future<void> Function(Rig rig) start,
    bool light = false,
    bool fromHome = false,
    bool connected = true,
    RideSharer? share,
  }) async {
    final h = Harness.paired();
    await h.run(tester, () async {
      await h.halo.load();
      await h.halo.connect();
      if (!connected) await h.halo.disconnect();
    });
    final rig = Rig(h);
    addTearDown(rig.dispose);
    rig.routing
      ..street = 'Rue Rachel Est'
      ..time = const Duration(minutes: 12);
    await start(rig);
    await h.show(
      tester,
      fromHome ? const _Home() : RideScreen(share: share ?? shareRide),
      light: light,
    );
    if (fromHome) {
      await tester.tap(find.text('Home'));
      await h.settle(tester);
    }
    return rig;
  }

  /// What the phone was asked to vibrate: "heavyImpact", "selectionClick", or "long".
  List<String> haptics(WidgetTester tester) {
    final log = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'HapticFeedback.vibrate') {
        log.add(
          call.arguments == null
              ? 'long'
              : '${call.arguments}'.replaceFirst('HapticFeedbackType.', ''),
        );
      }
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    return log;
  }

  Place place(double east, double north, [String name = market]) =>
      Place(name: name, detail: 'Montréal', position: at(east, north));

  testWidgets(
    'before the first position it waits for GPS; going back ends the ride and returns Home',
    (tester) async {
      final rig = await open(
        tester,
        fromHome: true,
        start: (rig) => rig.rideTo(tester, place(2300, -1900)),
      );
      expect(find.text('Waiting for GPS'), findsOneWidget);
      expect(rich('Finding you'), findsOneWidget);
      expect(find.text('Stay in the open for a moment'), findsOneWidget);
      expect(rich('4.2 km left'), findsOneWidget);
      expect(scene(tester), const HaloScene.searching());
      await rig.h.shoot(tester, 'ride_gps');

      await tester.binding.handlePopRoute();
      await rig.h.settle(tester);
      expect(rig.nav.phase, NavPhase.idle);
      expect(find.byType(RideScreen), findsNothing);
      expect(find.text('Home'), findsOneWidget);
    },
  );

  for (final light in [false, true]) {
    testWidgets('far from a turn it says how long to go straight${light ? ', light theme' : ''}', (
      tester,
    ) async {
      final rig = await open(
        tester,
        light: light,
        start: (rig) => rig.rideTo(tester, place(1200, -1900)),
      );
      await rig.fix(tester, 0, 0);
      await rig.h.settle(tester);
      expect(find.text('Straight on for'), findsOneWidget);
      expect(rich('1.2'), findsOneWidget);
      expect(find.text('then Rue Rachel Est'), findsOneWidget);
      expect(rich('3.1 km left · 12 min'), findsOneWidget);
      expect(scene(tester), HaloScene.turn(angle: 0, distance: 1200));
      await rig.h.shoot(tester, light ? 'ride_on_route_light' : 'ride_on_route');
    });
  }

  testWidgets('near a turn it names it, grows the arc and vibrates at 100 m and 20 m', (
    tester,
  ) async {
    final log = haptics(tester);
    final rig = await open(tester, start: (rig) => rig.rideTo(tester, place(1200, -1900)));
    await rig.fix(tester, 0, 0);
    expect(log, isEmpty);
    await rig.fix(tester, 1120, 0);
    await rig.h.settle(tester);
    expect(find.text('Turn right in'), findsOneWidget);
    expect(rich('80'), findsOneWidget);
    expect(find.text('Rue Rachel Est'), findsOneWidget);
    expect(rich('2.0 km left · 8 min'), findsOneWidget);
    final ring = scene(tester);
    expect(ring.angle, 90);
    expect(ring.span, closeTo(3 + 8 * (1 - 80 / 300), 0.01));
    expect(log, ['heavyImpact', 'heavyImpact'], reason: 'right is two short pulses');
    await rig.h.shoot(tester, 'ride_approach');

    await rig.fix(tester, 1150, 0);
    await rig.h.settle(tester);
    expect(log, hasLength(2), reason: 'once per threshold');
    await rig.fix(tester, 1185, 0);
    await rig.h.settle(tester);
    expect(log, hasLength(4));
  });

  testWidgets('a left turn is one long pulse, and none with the setting off', (tester) async {
    final log = haptics(tester);
    final route = NavRoute(
      points: [at(0, 0), at(600, 0), at(600, 800), at(1400, 800)],
      maneuvers: const [
        Maneuver(pointIndex: 1, angle: -90, text: 'Turn left'),
        Maneuver(pointIndex: 2, angle: 90, text: 'Turn right'),
      ],
      destination: 'Canal loop',
    );
    final rig = await open(
      tester,
      start: (rig) async {
        unawaited(rig.nav.startGpx(route, from: GpxStart.fromHere));
        await tester.pump();
      },
    );
    await rig.fix(tester, 0, 0);
    await rig.fix(tester, 510, 0);
    await rig.h.settle(tester);
    expect(find.text('Turn left in'), findsOneWidget);
    expect(
      find.text('Turn left'),
      findsNothing,
      reason: 'a turn without a street name is not said twice',
    );
    expect(scene(tester).angle, 270);
    expect(log, ['long']);

    log.clear();
    await rig.h.settings.setBool('turnVibration', false);
    await rig.fix(tester, 600, 400);
    await rig.fix(tester, 600, 720);
    await rig.h.settle(tester);
    expect(find.text('Turn right in'), findsOneWidget);
    expect(log, isEmpty);
  });

  testWidgets('off the route it points back, then looks for a new route', (tester) async {
    final log = haptics(tester);
    final rig = await open(tester, start: (rig) => rig.rideTo(tester, place(1200, -1900)));
    await rig.fix(tester, 500, 0);
    await rig.fix(tester, 600, 0);
    await rig.fix(tester, 560, 40);
    log.clear();
    await rig.fix(tester, 520, 80);
    await rig.fix(tester, 480, 120);
    await rig.h.settle(tester);
    expect(find.text('Off route. Head this way for'), findsOneWidget);
    expect(rich('120'), findsOneWidget);
    expect(find.text('back to the route'), findsOneWidget);
    expect(scene(tester), const HaloScene.offRoute(225));
    expect(log, ['heavyImpact', 'heavyImpact', 'heavyImpact'], reason: 'three short pulses');
    await rig.h.shoot(tester, 'ride_off_route');

    rig.routing.hold = Completer();
    await rig.fix(tester, 440, 160);
    await rig.fix(tester, 400, 200);
    await rig.fix(tester, 360, 240);
    await rig.h.settle(tester);
    expect(rig.nav.rerouting, isTrue);
    expect(find.text('Keep riding'), findsOneWidget);
    expect(rich('New route'), findsOneWidget);
    expect(find.text('Ready in a few seconds'), findsOneWidget);
    expect(scene(tester), const HaloScene.searching());
    await rig.h.shoot(tester, 'ride_reroute');

    rig.routing.hold!.complete();
    await tester.pump();
    await rig.fix(tester, 360, 240);
    await rig.h.settle(tester);
    expect(find.text('Straight on for'), findsOneWidget);
    expect(rich('840'), findsOneWidget);
  });

  testWidgets('riding a saved route backwards: turn around, or reverse the route', (tester) async {
    final log = haptics(tester);
    final route = NavRoute(
      points: [at(0, 0), at(1000, 0), at(1000, -800)],
      maneuvers: const [Maneuver(pointIndex: 1, angle: 90, text: 'Turn right')],
      destination: 'Lakeside loop',
    );
    final rig = await open(
      tester,
      start: (rig) async {
        unawaited(rig.nav.startGpx(route, from: GpxStart.fromHere));
        await tester.pump();
      },
    );
    for (final east in [0.0, 100.0, 200.0, 300.0, 250.0, 200.0, 160.0]) {
      await rig.fix(tester, east, 0);
    }
    log.clear();
    await rig.fix(tester, 120, 0);
    await rig.h.settle(tester);
    expect(find.text('You are following the route backwards'), findsOneWidget);
    expect(rich('Turn around'), findsOneWidget);
    expect(find.text('Reverse route'), findsOneWidget);
    expect(scene(tester), const HaloScene.wrongWay());
    expect(log, ['long']);
    await rig.h.shoot(tester, 'ride_wrong_way');

    await tester.tap(find.text('Reverse route'));
    await tester.pump();
    await rig.fix(tester, 80, 0);
    await rig.h.settle(tester);
    expect(Geo.distance(rig.nav.route!.points.first, at(1000, -800)), lessThan(1));
    expect(rich('Turn around'), findsNothing);
    expect(find.text('Straight on for'), findsOneWidget);
  });

  testWidgets('a route to a place cannot be reversed: ignore the warning or end the ride', (
    tester,
  ) async {
    final rig = await open(tester, start: (rig) => rig.rideTo(tester, place(1200, -1900)));
    for (final east in [0.0, 100.0, 200.0, 300.0, 250.0, 200.0, 160.0, 120.0]) {
      await rig.fix(tester, east, 0);
    }
    await rig.h.settle(tester);
    expect(rich('Turn around'), findsOneWidget);
    expect(find.text('Reverse route'), findsNothing);
    expect(find.text('End ride'), findsOneWidget);

    await tester.tap(find.text('Ignore'));
    await rig.h.settle(tester);
    expect(rig.nav.wrongWay, isFalse);
    expect(find.text('Straight on for'), findsOneWidget);
  });

  testWidgets('arriving fills the ring; Done shows the summary, and its Done goes Home', (
    tester,
  ) async {
    final log = haptics(tester);
    final rig = await open(
      tester,
      fromHome: true,
      start: (rig) => rig.rideTo(tester, place(2300, -2000)),
    );
    for (var east = 0.0; east <= 2300; east += 100) {
      await rig.fix(tester, east, 0, seconds: 24);
    }
    for (var south = 100.0; south < 2000; south += 100) {
      await rig.fix(tester, 2300, -south, seconds: 24);
    }
    await rig.h.settle(tester);
    log.clear();
    await rig.fix(tester, 2300, -2000, seconds: 24);
    await rig.h.settle(tester);
    expect(rig.nav.phase, NavPhase.arrived);
    expect(find.text('You have arrived at'), findsOneWidget);
    expect(rich('Arrived'), findsOneWidget);
    expect(find.text(market), findsOneWidget);
    expect(rich('4.3 km in 17 min'), findsOneWidget);
    expect(scene(tester), const HaloScene.arrived());
    expect(log, [
      'heavyImpact',
      'selectionClick',
      'selectionClick',
    ], reason: 'a heavy impact, two ticks');
    await rig.h.shoot(tester, 'ride_arrived');

    await tester.tap(find.text('Done'));
    await rig.h.settle(tester);
    expect(rig.nav.phase, NavPhase.summary);
    expect(find.byType(RideSummaryScreen), findsOneWidget);
    expect(rich('4.3'), findsOneWidget);
    expect(find.text('Thursday 17 December · 18:04 to 18:21'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await rig.h.settle(tester);
    expect(rig.nav.phase, NavPhase.idle);
    expect(find.byType(RideScreen), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('new rain shows in a banner and circles the ring for two laps', (tester) async {
    final rig = await open(
      tester,
      start: (rig) async {
        await rig.rideTo(tester, place(1200, -1900));
        await rig.forecastRain(tester);
      },
    );
    await rig.fix(tester, 0, 0);
    await rig.h.settle(tester);
    expect(rich('Rain in'), findsNothing);
    expect(scene(tester), HaloScene.turn(angle: 0, distance: 1200));

    unawaited(rig.alerts!.setRainEnabled(true).then((_) => rig.alerts!.checkRain()));
    await tester.pump();
    await rig.h.settle(tester, const Duration(milliseconds: 600));
    expect(rich('Rain in 15 min · light, about 15 min'), findsOneWidget);
    expect(scene(tester), const HaloScene.rain());
    expect(find.text('Straight on for'), findsOneWidget, reason: 'the turn stays on the screen');
    await rig.h.shoot(tester, 'ride_rain');

    await rig.h.settle(tester, const Duration(seconds: 2));
    expect(scene(tester), HaloScene.turn(angle: 0, distance: 1200));
    expect(rich('Rain in 15 min'), findsOneWidget);
    rig.dispose();
  });

  testWidgets('rain waits on the ring while a turn is under 100 m away', (tester) async {
    final rig = await open(
      tester,
      start: (rig) async {
        await rig.rideTo(tester, place(1200, -1900));
        await rig.forecastRain(tester);
      },
    );
    await rig.fix(tester, 0, 0);
    await rig.fix(tester, 1120, 0);
    unawaited(rig.alerts!.setRainEnabled(true).then((_) => rig.alerts!.checkRain()));
    await tester.pump();
    await rig.h.settle(tester, const Duration(milliseconds: 400));
    expect(rich('Rain in 15 min'), findsOneWidget);
    expect(scene(tester).hue, HaloHue.go);

    await rig.fix(tester, 1200, -100);
    await tester.pump(const Duration(milliseconds: 100));
    expect(scene(tester), const HaloScene.rain());
    await rig.h.settle(tester, const Duration(seconds: 3));
    expect(scene(tester).hue, HaloHue.go);
    rig.dispose();
  });

  for (final light in [false, true]) {
    testWidgets('compass mode points at the place${light ? ', light theme' : ''}', (tester) async {
      final rig = await open(
        tester,
        light: light,
        fromHome: true,
        start: (rig) async {
          unawaited(rig.nav.startCompass(place(1697, 1697)));
          await tester.pump();
        },
      );
      expect(rich('Finding you'), findsOneWidget);
      await rig.fix(tester, 0, -20, seconds: 4);
      await rig.fix(tester, 0, -10, seconds: 4);
      await rig.fix(tester, 0, 0, seconds: 4);
      await rig.h.settle(tester);
      expect(find.text('COMPASS · NO ROUTE'), findsOneWidget);
      expect(rich('2.4'), findsOneWidget);
      expect(find.text('IN A STRAIGHT LINE'), findsOneWidget);
      expect(find.text(market), findsOneWidget);
      expect(rich('North-east · 45°'), findsOneWidget);
      expect(scene(tester), const HaloScene.compass(45));
      await rig.h.shoot(tester, light ? 'ride_compass_light' : 'ride_compass');
      if (light) return;

      // Twenty metres are not worth a summary: ending goes straight Home.
      await tester.tap(find.text('End'));
      await rig.h.settle(tester);
      expect(rig.nav.phase, NavPhase.idle);
      expect(find.text('Home'), findsOneWidget);
    });
  }

  testWidgets('with the halo out of reach the turns go on and a banner says so', (tester) async {
    final rig = await open(
      tester,
      connected: false,
      start: (rig) => rig.rideTo(tester, place(1200, -1660)),
    );
    expect(rig.h.halo.phase, HaloPhase.disconnected);
    await rig.fix(tester, 0, 0);
    await rig.fix(tester, 960, 0);
    await rig.h.settle(tester);
    expect(
      find.text('Halo out of reach. Reconnecting; your turns continue here on the phone.'),
      findsOneWidget,
    );
    expect(find.text('Turn right in'), findsOneWidget);
    expect(rich('240'), findsOneWidget);
    expect(rich('1.9 km left · 8 min'), findsOneWidget);
    expect(scene(tester), const HaloScene.off());
    await rig.h.shoot(tester, 'ride_lost');
  });

  testWidgets('a free ride counts the distance; ending it shows the summary, which can be shared', (
    tester,
  ) async {
    final shared = <RideShare>[];
    final rig = await open(
      tester,
      share: (share) async => shared.add(share),
      start: (rig) async {
        unawaited(rig.nav.startFreeRide());
        await tester.pump();
      },
    );
    for (var east = 0.0; east <= 2400; east += 60) {
      await rig.fix(tester, east, east * 0.4);
    }
    await rig.h.settle(tester);
    expect(find.text('FREE RIDE · NO ROUTE'), findsOneWidget);
    expect(rich('2.6'), findsOneWidget);
    expect(find.text('RIDDEN'), findsOneWidget);
    expect(find.text('Speed'), findsOneWidget);
    expect(rich('6:40 riding'), findsOneWidget);
    expect(scene(tester), const HaloScene.idle());
    await rig.h.shoot(tester, 'ride_free');

    await tester.tap(find.text('End ride'));
    await rig.h.settle(tester);
    expect(rig.nav.phase, NavPhase.summary);
    expect(find.text('Free ride'), findsOneWidget);
    expect(find.text('Riding time'), findsOneWidget);
    expect(rich('6:40'), findsOneWidget);

    await tester.tap(find.text('Share'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(shared, hasLength(1));
    expect(shared.single.text, startsWith('Free ride: 2.6 km in 6:40'));
  });

  for (final light in [false, true]) {
    testWidgets('the summary of a sample ride${light ? ', light theme' : ''}', (tester) async {
      final h = Harness.paired();
      addTearDown(h.dispose);
      await h.show(
        tester,
        RideSummaryScreen(ride: sampleRide(), onDone: () {}, share: (_) async {}),
        light: light,
      );
      expect(find.text(market), findsOneWidget);
      expect(find.text('Thursday 17 December · 18:04 to 18:42'), findsOneWidget);
      expect(rich('12.4'), findsOneWidget);
      for (final text in ['38:12', '19.5 km/h', '34.2 km/h', '96 m']) {
        expect(find.text(text, findRichText: true), findsOneWidget, reason: text);
      }
      for (final name in ['Riding time', 'Average speed', 'Top speed', 'Climb']) {
        expect(find.text(name), findsOneWidget);
      }
      await h.shoot(tester, light ? 'ride_summary_light' : 'ride_summary');

      if (light) return;
      await h.settings.setMetric(false);
      await h.settings.setIs24h(false);
      await h.settle(tester, const Duration(milliseconds: 200));
      expect(rich('7.7'), findsOneWidget);
      expect(find.text('Thursday 17 December · 6:04 pm to 6:42 pm'), findsOneWidget);
    });
  }

  testWidgets('nothing overflows at twice the text size on a small phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final rig = await open(tester, start: (rig) => rig.rideTo(tester, place(1200, -1900)));
    tester.view.physicalSize = const Size(640, 1136);
    await rig.fix(tester, 0, 0);
    await rig.fix(tester, 1120, 0);
    await rig.h.settle(tester);
    expect(find.text('Turn right in'), findsOneWidget);
    for (final east in [1000.0, 900.0, 800.0, 700.0]) {
      await rig.fix(tester, east, 0);
    }
    await rig.h.settle(tester);
    expect(rich('Turn around'), findsOneWidget);
    unawaited(rig.nav.stop());
    await rig.h.settle(tester);
    expect(find.byType(RideSummaryScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
