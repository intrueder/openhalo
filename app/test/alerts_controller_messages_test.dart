// Message alerts: which notifications reach the device, and how often.

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/alerts/alerts_platform.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/alerts_rig.dart';

void main() {
  useAlertsController();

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
}
