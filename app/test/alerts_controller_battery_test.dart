// The low-battery reminders and the ongoing notification on the phone.

import 'package:flutter_test/flutter_test.dart';

import 'support/alerts_rig.dart';

void main() {
  useAlertsController();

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
