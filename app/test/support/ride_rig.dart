// A ride on fakes for the widget tests of the riding screen and the summary: the halo, GPS and
// routing of nav_fakes.dart, rain alerts that the test can trigger, and sample data.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/alerts/alerts_controller.dart';
import 'package:openhalo/alerts/alerts_platform.dart';
import 'package:openhalo/alerts/rain.dart';
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/nav/data/daily_goal.dart';
import 'package:openhalo/nav/models/place.dart';
import 'package:openhalo/nav/nav_controller.dart';
import 'package:openhalo/nav/nav_phase.dart';
import 'package:openhalo/ui/core/design_system.dart';
import 'package:openhalo/ui/core/halo/halo_scene.dart';
import 'package:openhalo/ui/core/halo/halo_widgets.dart';
import 'package:openhalo/ui/features/ride/views/ride_screen.dart';
import 'package:openhalo/ui/features/ride/views/ride_summary_screen.dart';
import 'package:sh2_core/sh2_core.dart';

import 'harness.dart';
import 'nav_fakes.dart';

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
    h.nav = nav;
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
    h.alerts = alerts!;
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

/// A finished ride of 12.4 km to the market, for the summary.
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

/// Where most of the test rides go.
const market = 'Marché Jean-Talon';

/// Text in a rich text, such as the line under the ring.
Finder rich(String text) => find.textContaining(text, findRichText: true);

/// What the halo on screen shows.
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

/// A place [east] and [north] metres from where the ride starts.
Place place(double east, double north, [String name = market]) =>
    Place(name: name, detail: 'Montréal', position: at(east, north));
