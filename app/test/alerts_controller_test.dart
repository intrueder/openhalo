import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/alerts/alerts_controller.dart';
import 'package:openhalo/alerts/alerts_platform.dart';
import 'package:openhalo/alerts/rain.dart';
import 'package:openhalo/settings.dart';
import 'package:sh2_core/sh2_core.dart';

class FakeDevice extends ChangeNotifier implements AlertsDevice {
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

  @override
  Future<bool> accessGranted() async => granted;
  @override
  Future<void> openAccessSettings() async => opened++;
  @override
  Future<List<InstalledApp>> launchableApps() async => const [
    InstalledApp(package: 'org.signal', label: 'Signal'),
  ];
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

  @override
  Future<bool> phoneGranted() async => phone;
  @override
  Future<bool> requestPhone() async => phone = true;
  @override
  Future<bool> notificationsGranted() async => notify;
  @override
  Future<bool> requestNotifications() async => notify = true;
}

void main() {
  late FakeDevice device;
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

  setUp(() {
    device = FakeDevice();
    store = MemoryStore();
    phone = FakePhone();
    notifications = FakeNotifications();
    notifier = FakeNotifier();
    weather = FakeWeather();
    permissions = FakePermissions();
    now = DateTime.utc(2026, 12, 17, 8);
    turn.value = null;
  });

  tearDown(() => alerts.dispose());

  final callOn = [
    Sh2Commands.incomingCall('Incoming call'),
    Sh2Commands.playSound(Sh2Commands.callTrack, volume: 50, repeat: 18),
  ];
  final callOff = [Sh2Commands.notificationOff(), Sh2Commands.stopSound()];

  group('calls', () {
    setUp(() async {
      await store.write('alerts.calls', '1');
      await create().start();
    });

    test('ringing shows the call and plays the ringtone; picking up clears both', () {
      phone.states.add(CallState.idle);
      expect(device.sent, isEmpty);
      phone.states.add(CallState.ringing);
      expect(device.sent, callOn);
      expect(alerts.ringing, isTrue);
      phone.states.add(CallState.ringing);
      expect(device.sent, callOn);
      phone.states.add(CallState.offHook);
      expect(device.sent, [...callOn, ...callOff]);
      expect(alerts.ringing, isFalse);
      phone.states.add(CallState.idle);
      expect(device.sent, hasLength(4));
    });

    test('a call that ends unanswered clears the device', () {
      phone.states.add(CallState.ringing);
      phone.states.add(CallState.idle);
      expect(device.sent, [...callOn, ...callOff]);
    });

    test('one short tap silences the call until the next one', () {
      phone.states.add(CallState.ringing);
      device.tap('l');
      device.tap('ss');
      expect(device.sent, callOn);
      device.tap('s');
      expect(device.sent, [...callOn, ...callOff]);
      expect(alerts.ringing, isFalse);
      // The same call goes on ringing on the phone and then ends: nothing more for the device.
      device.tap('s');
      phone.states.add(CallState.ringing);
      phone.states.add(CallState.idle);
      expect(device.sent, hasLength(4));
      phone.states.add(CallState.ringing);
      expect(device.sent, [...callOn, ...callOff, ...callOn]);
    });

    test('a tap without a call does nothing', () {
      device.tap('s');
      expect(device.sent, isEmpty);
    });

    test('listens only while enabled, permitted and connected', () async {
      expect(phone.states.hasListener, isTrue);
      device.update(() => device.connected = false);
      expect(phone.states.hasListener, isFalse);
      device.update(() => device.connected = true);
      expect(phone.states.hasListener, isTrue);
      await alerts.setCallsEnabled(false);
      expect(phone.states.hasListener, isFalse);
      expect(store.read('alerts.calls'), '0');
    });

    test('turning call alerts off during a call clears the device', () async {
      phone.states.add(CallState.ringing);
      await alerts.setCallsEnabled(false);
      expect(device.sent, [...callOn, ...callOff]);
      expect(alerts.ringing, isFalse);
    });
  });

  test('calls wait for the phone permission', () async {
    permissions.phone = false;
    await create().start();
    await alerts.setCallsEnabled(true);
    expect(alerts.phoneGranted, isFalse);
    expect(phone.listens, 0);
    expect(await alerts.requestPhonePermission(), isTrue);
    expect(phone.listens, 1);
  });

  test('everything that needs a permission or sends data away is off at first', () async {
    await create().start();
    expect([
      alerts.callsEnabled,
      alerts.messagesEnabled,
      alerts.rainEnabled,
    ], everyElement(isFalse));
    expect([alerts.lowBatteryEnabled, alerts.ongoingEnabled], everyElement(isTrue));
    expect(alerts.allowedPackages, isEmpty);
    expect(phone.listens, 0);
    expect(notifications.stream.hasListener, isFalse);
    expect(weather.asked, isEmpty);
  });

  group('messages', () {
    Uint8List message(String text) =>
        Sh2Commands.notification(icon: NotificationIcon.message, text: text);

    setUp(() async {
      await store.write('alerts.messages', '1');
      await create().start();
    });

    test('nothing is relayed until the user picks an app', () async {
      notifications.post('org.signal', 'Signal', 'Ana');
      expect(device.sent, isEmpty);
      await alerts.setAppAllowed('org.signal', true);
      expect(store.read('alerts.apps'), '["org.signal"]');
      notifications.post('org.signal', 'Signal', 'Ana');
      notifications.post('com.other', 'Other', 'Ben');
      expect(device.sent, [message('Signal')]);
      await alerts.setAppAllowed('org.signal', false);
      now = now.add(const Duration(minutes: 5));
      notifications.post('org.signal', 'Signal', 'Ana');
      expect(device.sent, hasLength(1));
    });

    test('only the app name is sent, cut to 29 characters', () async {
      await alerts.setAppAllowed('org.long', true);
      notifications.post('org.long', 'A very long application name indeed', 'Maximilian');
      expect(device.sent.single, message('A very long application name indeed'.substring(0, 29)));
    });

    test('at most one in 5 seconds, and the same app not twice in a minute', () async {
      await alerts.setAppAllowed('org.signal', true);
      await alerts.setAppAllowed('org.mail', true);
      notifications.post('org.signal', 'Signal', 'Ana');
      now = now.add(const Duration(seconds: 4));
      notifications.post('org.mail', 'Mail', 'Ben');
      expect(device.sent, [message('Signal')]);
      now = now.add(const Duration(seconds: 1));
      notifications.post('org.signal', 'Signal', 'Ben');
      expect(device.sent, hasLength(1));
      notifications.post('org.mail', 'Mail', 'Ben');
      expect(device.sent, [message('Signal'), message('Mail')]);
      now = now.add(const Duration(seconds: 60));
      notifications.post('org.mail', 'Mail', 'Ben');
      expect(device.sent, hasLength(3));
    });

    test('ongoing, summary and silent notifications and those of this app are dropped', () async {
      await alerts.setAppAllowed('org.signal', true);
      await alerts.setAppAllowed('io.github.intrueder.openhalo', true);
      notifications.post('org.signal', 'Signal', 'Call in progress', ongoing: true);
      notifications.post('org.signal', 'Signal', '3 new messages', groupSummary: true);
      notifications.post('org.signal', 'Signal', 'Checking for messages', silent: true);
      notifications.post('io.github.intrueder.openhalo', 'OpenHalo', 'SmartHalo battery at 18 %');
      expect(device.sent, isEmpty);
    });

    test('a ringing call keeps the display', () async {
      await alerts.setCallsEnabled(true);
      await alerts.setAppAllowed('org.signal', true);
      phone.states.add(CallState.ringing);
      notifications.post('org.signal', 'Signal', 'Ana');
      expect(device.sent, callOn);
    });

    test('listens only with notification access and a connected device', () async {
      expect(notifications.stream.hasListener, isTrue);
      device.update(() => device.connected = false);
      expect(notifications.stream.hasListener, isFalse);
      device.update(() => device.connected = true);
      notifications.granted = false;
      await alerts.refreshPermissions();
      expect(alerts.notificationAccessGranted, isFalse);
      expect(notifications.stream.hasListener, isFalse);
      await alerts.openNotificationAccessSettings();
      expect(notifications.opened, 1);
    });
  });

  group('rain', () {
    setUp(() => store.write('alerts.rain', '1'));

    test('alerts once when rain comes within the hour, then stays quiet for the spell', () async {
      weather.reply = forecast(now, [0, 0, 1.2, 1.2]);
      await create().start();
      await pumpEventQueue();
      expect(weather.asked, [(45.52319, -73.58172)]);
      expect(device.sent, [Sh2Commands.rainAlert('Rain in 20 min')]);
      expect(alerts.rainMinutes, 20);
      expect(alerts.rain!.lastsMinutes, 30);

      now = now.add(const Duration(minutes: 5));
      await alerts.checkRain();
      expect(weather.asked, hasLength(1));
      expect(alerts.rainMinutes, 15);

      now = now.add(const Duration(minutes: 5));
      await alerts.checkRain();
      expect(weather.asked, hasLength(2));
      expect(device.sent, hasLength(1));
    });

    test('alerts again for new rain after a dry forecast and 45 minutes', () async {
      weather.reply = forecast(now, [0, 0, 1.2]);
      await create().start();
      await pumpEventQueue();
      expect(device.sent, hasLength(1));
      now = now.add(const Duration(minutes: 45));
      weather.reply = forecast(now, [0, 0, 0, 0, 0, 0]);
      await alerts.checkRain();
      expect(alerts.rainMinutes, isNull);
      now = now.add(const Duration(minutes: 10));
      weather.reply = forecast(now, [0, 0, 0, 0.5]);
      await alerts.checkRain();
      expect(device.sent, [
        Sh2Commands.rainAlert('Rain in 20 min'),
        Sh2Commands.rainAlert('Rain in 35 min'),
      ]);
    });

    test('says nothing when it rains already or stays dry', () async {
      weather.reply = forecast(now, [0.8, 0.8]);
      await create().start();
      await pumpEventQueue();
      expect(alerts.rainMinutes, 0);
      weather.reply = forecast(now, [0, 0, 0, 0, 0, 0]);
      now = now.add(const Duration(minutes: 10));
      await alerts.checkRain();
      expect(alerts.rainMinutes, isNull);
      expect(device.sent, isEmpty);
    });

    test('a failed forecast is not a dry one, and an old forecast is forgotten', () async {
      weather.reply = forecast(now, [0, 0, 1.2, 1.2, 1.2, 1.2, 1.2]);
      await create().start();
      await pumpEventQueue();
      expect(device.sent, hasLength(1));
      weather.reply = null;
      for (var i = 0; i < 5; i++) {
        now = now.add(const Duration(minutes: 10));
        await alerts.checkRain();
      }
      expect(alerts.rainMinutes, isNull);
      weather.reply = forecast(now, [0, 0, 1.2]);
      now = now.add(const Duration(minutes: 10));
      await alerts.checkRain();
      // No dry forecast in between: still the spell the rider was told about.
      expect(device.sent, hasLength(1));
    });

    test('waits for a call to end', () async {
      await store.write('alerts.calls', '1');
      weather.reply = forecast(now, [0, 0, 1.2]);
      device.connected = false;
      await create().start();
      device.update(() => device.connected = true);
      phone.states.add(CallState.ringing);
      await pumpEventQueue();
      expect(device.sent, callOn);
      phone.states.add(CallState.idle);
      now = now.add(const Duration(minutes: 1));
      await alerts.checkRain();
      expect(device.sent.last, Sh2Commands.rainAlert('Rain in 20 min'));
    });

    testWidgets('asks for a forecast every 10 minutes while enabled and connected', (tester) async {
      weather.reply = forecast(tester.binding.clock.now(), [0, 0, 0, 0, 0, 0, 0, 0]);
      await create(clock: tester.binding.clock.now).start();
      await tester.pump();
      expect(weather.asked, hasLength(1));
      await tester.pump(const Duration(minutes: 9, seconds: 59));
      expect(weather.asked, hasLength(1));
      await tester.pump(const Duration(minutes: 20));
      expect(weather.asked, hasLength(3));

      device.update(() => device.connected = false);
      await tester.pump(const Duration(minutes: 30));
      expect(weather.asked, hasLength(3));
      device.update(() => device.connected = true);
      await tester.pump();
      expect(weather.asked, hasLength(4));

      await alerts.setRainEnabled(false);
      await tester.pump(const Duration(minutes: 30));
      expect(weather.asked, hasLength(4));
      expect(alerts.rainMinutes, isNull);
    });
  });

  group('low battery', () {
    setUp(() async {
      await create().start();
      notifier.log.clear();
    });

    test('one phone notification at 20 %, the next only after more than 30 %', () {
      device.battery(21);
      expect(alerts.lowBattery, isFalse);
      device.battery(20);
      expect(notifier.log, ['battery: SmartHalo battery at 20 %']);
      expect(alerts.lowBattery, isTrue);
      device.battery(19);
      device.battery(25);
      device.battery(30);
      device.battery(18);
      expect(notifier.log, hasLength(1));
      expect(alerts.lowBattery, isTrue);
      device.battery(31);
      expect(alerts.lowBattery, isFalse);
      expect(notifier.log.last, 'cancel battery');
      device.battery(20);
      expect(notifier.log.last, 'battery: SmartHalo battery at 20 %');
    });

    test('one more reminder at 10 %, then none', () {
      device.battery(18);
      device.battery(10);
      device.battery(9);
      device.battery(12);
      device.battery(4);
      expect(notifier.log, [
        'battery: SmartHalo battery at 18 %',
        'battery: SmartHalo battery at 10 %',
      ]);
    });

    test('the polled state counts as well', () {
      device.update(() => device.batteryPercent = 15);
      expect(notifier.log.where((entry) => entry.startsWith('battery')), [
        'battery: SmartHalo battery at 15 %',
      ]);
      expect(alerts.lowBattery, isTrue);
    });

    test('turned off or without the permission, only the flag for the UI changes', () async {
      await alerts.setLowBatteryEnabled(false);
      device.battery(15);
      expect(alerts.lowBattery, isTrue);
      expect(notifier.log.where((entry) => entry.startsWith('battery')), isEmpty);
    });
  });

  group('ongoing notification', () {
    test('shows name, battery and light while connected and follows changes', () async {
      device.connected = false;
      await create().start();
      expect(notifier.log, ['cancel ongoing']);
      device.update(() => device.connected = true);
      expect(notifier.log.last, 'ongoing: Commuter · 82% | Connected. Light off. | Light on');
      device.update(() {});
      expect(notifier.log, hasLength(2));
      device.update(() => device.batteryPercent = 81);
      expect(notifier.log.last, 'ongoing: Commuter · 81% | Connected. Light off. | Light on');
      device.update(() => device.connected = false);
      expect(notifier.log.last, 'cancel ongoing');
    });

    test('the button toggles the light', () async {
      await create().start();
      notifier.toggleLight();
      expect(device.lightOn, isTrue);
      expect(notifier.log.last, 'ongoing: Commuter · 82% | Connected. Light on. | Light off');
      notifier.toggleLight();
      expect(device.lightOn, isFalse);
    });

    test('shows the next turn while navigating', () async {
      await create().start();
      turn.value = 'Turn right in 80 m';
      expect(notifier.log.last, 'ongoing: Commuter · 82% | Turn right in 80 m | Light on');
      turn.value = null;
      expect(notifier.log.last, 'ongoing: Commuter · 82% | Connected. Light off. | Light on');
    });

    test('needs the notification permission and its own switch', () async {
      permissions.notify = false;
      await create().start();
      expect(notifier.log, ['cancel ongoing']);
      expect(await alerts.requestNotificationPermission(), isTrue);
      expect(notifier.log, hasLength(2));
      await alerts.setOngoingEnabled(false);
      expect(notifier.log.last, 'cancel ongoing');
    });
  });
}
