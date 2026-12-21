// An AlertsController on the fakes of alerts_fakes.dart, for the alerts_controller_*_test files.
// The state is top-level so that the tests read it as if it were local to their main(); each
// test file runs in its own isolate, so no two files share it.

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/alerts/alerts_controller.dart';
import 'package:openhalo/alerts/alerts_platform.dart';
import 'package:openhalo/alerts/rain.dart';
import 'package:openhalo/core/settings.dart';
import 'package:sh2_core/sh2_core.dart';

import 'alerts_fakes.dart';

late FakeAlertsDevice device;
late MemoryStore store;
late FakePhone phone;
late FakeNotifications notifications;
late FakeNotifier notifier;
late FakeWeather weather;
late FakePermissions permissions;
late DateTime now;
late AlertsController alerts;
final turn = ValueNotifier<String?>(null);

AlertsController create({DateTime Function()? clock}) => alerts = AlertsController(
  device: device,
  store: store,
  phone: phone,
  notifications: notifications,
  notifier: notifier,
  weather: weather,
  permissions: permissions,
  position: () async => (latitude: 45.52319, longitude: -73.58172),
  turnSource: turn,
  nextTurnLine: () => turn.value,
  now: clock ?? () => now,
);

/// A forecast with rain in the slots that end 5 + 15 × index minutes after [from].
RainForecast forecast(DateTime from, List<double> millimetres) => RainForecast([
  for (final (i, mm) in millimetres.indexed)
    (end: from.add(Duration(minutes: 5 + 15 * i)), millimetres: mm),
]);

final callOn = [
  Sh2Commands.incomingCall('Incoming call'),
  Sh2Commands.playSound(Sh2Commands.callTrack, volume: 50, repeat: 18),
];
final callOff = [Sh2Commands.notificationOff(), Sh2Commands.stopSound()];

/// Fresh fakes before each test; the controller that [create] made is disposed of after it.
void useAlertsController() {
  setUp(() {
    device = FakeAlertsDevice();
    store = MemoryStore();
    phone = FakePhone();
    // The controller's tests know a single installed app.
    notifications = FakeNotifications()
      ..apps = const [InstalledApp(package: 'org.signal', label: 'Signal')];
    notifier = FakeNotifier();
    weather = FakeWeather();
    permissions = FakePermissions();
    now = DateTime.utc(2026, 12, 17, 8);
    turn.value = null;
  });

  tearDown(() => alerts.dispose());
}
