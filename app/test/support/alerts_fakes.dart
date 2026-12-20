// Stand-ins for Android behind an AlertsController, for the tests of the alert screens. The
// classes follow those of alerts_controller_test.dart.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:openhalo/alerts/alerts_controller.dart';
import 'package:openhalo/alerts/alerts_platform.dart';
import 'package:openhalo/alerts/rain.dart';
import 'package:openhalo/settings.dart';

class FakeAlertsDevice extends ChangeNotifier implements AlertsDevice {
  final sent = <Uint8List>[];
  final _events = StreamController<Uint8List>.broadcast(sync: true);

  @override
  bool connected = true;
  @override
  String name = 'Commuter';
  @override
  int? batteryPercent = 82;
  @override
  bool lightOn = false;

  @override
  Stream<Uint8List> get events => _events.stream;

  @override
  Future<void> send(Iterable<Uint8List> commands) async {
    if (connected) sent.addAll(commands);
  }

  @override
  Future<void> setLight(bool on) async {
    lightOn = on;
    notifyListeners();
  }
}

class FakePhone implements PhonePlatform {
  final states = StreamController<CallState>.broadcast(sync: true);

  @override
  Stream<CallState> callStates() => states.stream;
}

class FakeNotifications implements NotificationPlatform {
  final stream = StreamController<PostedNotification>.broadcast(sync: true);
  bool granted = true;
  int opened = 0;
  List<InstalledApp> apps = const [
    InstalledApp(package: 'com.android.calendar', label: 'Calendar'),
    InstalledApp(package: 'com.android.email', label: 'Email'),
    InstalledApp(package: 'org.thoughtcrime.securesms', label: 'Signal'),
    InstalledApp(package: 'org.telegram.messenger', label: 'Telegram'),
    InstalledApp(package: 'com.whatsapp', label: 'WhatsApp'),
  ];

  @override
  Future<bool> accessGranted() async => granted;
  @override
  Future<void> openAccessSettings() async => opened++;
  @override
  Future<List<InstalledApp>> launchableApps() async => apps;
  @override
  Stream<PostedNotification> posted() => stream.stream;
}

class FakeNotifier implements LocalNotifier {
  final log = <String>[];

  @override
  Future<void> init({required VoidCallback onToggleLight}) async {}
  @override
  Future<void> showOngoing({
    required String title,
    required String body,
    required String actionLabel,
  }) async => log.add('ongoing: $title | $body | $actionLabel');
  @override
  Future<void> cancelOngoing() async => log.add('cancel ongoing');
  @override
  Future<void> showLowBattery({required String title, required String body}) async =>
      log.add('battery: $title');
  @override
  Future<void> cancelLowBattery() async => log.add('cancel battery');
}

class FakeWeather implements WeatherClient {
  @override
  Future<RainForecast?> forecast({required double latitude, required double longitude}) async =>
      null;
}

class FakePermissions implements AlertPermissions {
  bool phone = true;
  bool notify = true;

  /// What the user answers in Android's dialog.
  bool grantWhenAsked = true;
  int phoneRequests = 0;
  int notifyRequests = 0;

  @override
  Future<bool> phoneGranted() async => phone;
  @override
  Future<bool> requestPhone() async {
    phoneRequests++;
    return phone = grantWhenAsked;
  }

  @override
  Future<bool> notificationsGranted() async => notify;
  @override
  Future<bool> requestNotifications() async {
    notifyRequests++;
    return notify = grantWhenAsked;
  }
}

/// An [AlertsController] on fakes. Change the fakes, then call [start].
class AlertsFakes {
  final device = FakeAlertsDevice();
  final store = MemoryStore();
  final phone = FakePhone();
  final notifications = FakeNotifications();
  final notifier = FakeNotifier();
  final permissions = FakePermissions();

  late final controller = AlertsController(
    device: device,
    store: store,
    phone: phone,
    notifications: notifications,
    notifier: notifier,
    weather: FakeWeather(),
    permissions: permissions,
    position: () async => null,
  );

  Future<AlertsController> start() async {
    await controller.start();
    return controller;
  }
}
