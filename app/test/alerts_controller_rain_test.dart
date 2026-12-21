// Rain alerts from the forecast: when they come, and when they stay quiet.

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/alerts/alerts_platform.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/alerts_rig.dart';

void main() {
  useAlertsController();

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
}
