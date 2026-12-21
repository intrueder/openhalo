// Call alerts, and which alerts are on before the user turns them on.

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/alerts/alerts_platform.dart';

import 'support/alerts_rig.dart';

void main() {
  useAlertsController();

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
}
