// Stand-ins for Android behind an AlertsController, for the tests of the controller and of the
// alert screens.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:openhalo/alerts/alerts_controller.dart';
import 'package:openhalo/alerts/alerts_platform.dart';
import 'package:openhalo/alerts/rain.dart';
import 'package:openhalo/core/settings.dart';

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
  Future<void> setLight(bool on) async => update(() => lightOn = on);

  void update(void Function() change) {
    change();
    notifyListeners();
  }

  void emit(List<int> message) => _events.add(Uint8List.fromList(message));

  /// [pattern] as in `TapEvent.pattern`: "sl" is short, then long.
  void tap(String pattern) {
    var longs = 0;
    for (var i = 0; i < pattern.length; i++) {
      if (pattern[i] == 'l') longs |= 1 << i;
    }
    emit([0, longs, pattern.length]);
  }

  void battery(int percent) => emit([4, percent, 20, 0]);
}

class FakePhone implements PhonePlatform {
  final states = StreamController<CallState>.broadcast(sync: true);
  int listens = 0;

  @override
  Stream<CallState> callStates() {
    listens++;
    return states.stream;
  }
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

  void post(
    String package,
    String label,
    String title, {
    bool ongoing = false,
    bool groupSummary = false,
    bool silent = false,
  }) => stream.add(
    PostedNotification(
      package: package,
      appLabel: label,
      ongoing: ongoing,
      groupSummary: groupSummary,
      silent: silent,
    ),
  );
}

class FakeNotifier implements LocalNotifier {
  final log = <String>[];
  late VoidCallback toggleLight;

  @override
  Future<void> init({required VoidCallback onToggleLight}) async => toggleLight = onToggleLight;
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
  final asked = <(double, double)>[];
  RainForecast? reply;

  @override
  Future<RainForecast?> forecast({required double latitude, required double longitude}) async {
    asked.add((latitude, longitude));
    return reply;
  }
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
