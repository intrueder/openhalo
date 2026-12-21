import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/alerts/alerts_controller.dart';
import 'package:openhalo/ui/core/design_system.dart';
import 'package:openhalo/ui/features/alerts/views/alerts_screen.dart';

import 'support/alerts_fakes.dart';
import 'support/harness.dart';

void main() {
  setUpAll(loadAppFonts);

  late Harness h;
  late AlertsFakes fakes;
  late AlertsController alerts;

  setUp(() {
    h = Harness.paired();
    fakes = AlertsFakes();
    alerts = fakes.controller;
  });

  Future<void> open(WidgetTester tester, {bool light = false}) async {
    await fakes.start();
    addTearDown(alerts.dispose);
    addTearDown(h.dispose);
    h.alerts = alerts;
    await h.show(tester, const AlertsScreen(), light: light);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pump();
    await tester.tap(find.text(text));
    await h.settle(tester);
  }

  Future<void> resume(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await h.settle(tester);
  }

  bool toggled(WidgetTester tester, String title) => tester
      .getSemantics(
        find.ancestor(of: find.text(title), matching: find.byType(MergeSemantics)).first,
      )
      .flagsCollection
      .isToggled
      .toBoolOrNull()!;

  for (final light in [false, true]) {
    testWidgets('the Alerts screen${light ? ', light' : ''}', (tester) async {
      // Rain alerts on a connected device keep a timer that outlives the test.
      fakes.device.connected = false;
      await alerts.setCallsEnabled(true);
      await alerts.setRainEnabled(true);
      await open(tester, light: light);

      expect(find.text('Alerts'), findsOneWidget);
      expect(find.textContaining("Only the app's name is read."), findsOneWidget);
      expect(toggled(tester, 'Incoming calls'), isTrue);
      expect(toggled(tester, 'Rain ahead'), isTrue);
      expect(toggled(tester, 'Halo status'), isTrue);
      expect(toggled(tester, 'Low battery'), isTrue);
      await h.shoot(tester, light ? 'alerts_main_light' : 'alerts_main');
    });
  }

  testWidgets('turning calls on leads through the phone permission', (tester) async {
    fakes.permissions.phone = false;
    await open(tester);
    expect(toggled(tester, 'Incoming calls'), isFalse);

    await tap(tester, 'Incoming calls');
    expect(find.text('Phone calls'), findsOneWidget);
    expect(find.text('ASKED WHEN YOU TURN ON CALL ALERTS'), findsOneWidget);
    expect(
      fakes.permissions.phoneRequests,
      0,
      reason: 'Android is asked only after the explanation',
    );
    expect(alerts.callsEnabled, isFalse);
    await h.shoot(tester, 'alerts_perm_phone');

    await tap(tester, 'Allow phone state');
    expect(fakes.permissions.phoneRequests, 1);
    expect(alerts.callsEnabled, isTrue);
    expect(find.text('Phone calls'), findsNothing);
    expect(toggled(tester, 'Incoming calls'), isTrue);

    await tap(tester, 'Incoming calls');
    expect(alerts.callsEnabled, isFalse);
  });

  testWidgets('the phone permission, light', (tester) async {
    fakes.permissions.phone = false;
    await open(tester, light: true);
    await tap(tester, 'Incoming calls');
    await h.shoot(tester, 'alerts_perm_phone_light');
  });

  testWidgets('"Not now" leaves calls off and asks Android nothing', (tester) async {
    fakes.permissions.phone = false;
    await open(tester);
    await tap(tester, 'Incoming calls');
    await tap(tester, 'Not now');

    expect(find.text('Alerts'), findsOneWidget);
    expect(fakes.permissions.phoneRequests, 0);
    expect(alerts.callsEnabled, isFalse);
  });

  testWidgets('a refused phone permission says so and leaves calls off', (tester) async {
    fakes.permissions
      ..phone = false
      ..grantWhenAsked = false;
    await open(tester);
    await tap(tester, 'Incoming calls');
    await tap(tester, 'Allow phone state');

    expect(find.textContaining('Android did not allow it.'), findsOneWidget);
    expect(alerts.callsEnabled, isFalse);
    await h.shoot(tester, 'alerts_perm_phone_refused');
  });

  testWidgets('a phone permission taken away shows calls as off', (tester) async {
    await alerts.setCallsEnabled(true);
    await open(tester);
    expect(toggled(tester, 'Incoming calls'), isTrue);

    fakes.permissions.phone = false;
    await resume(tester);
    expect(toggled(tester, 'Incoming calls'), isFalse);
  });

  testWidgets('choosing apps leads through notification access', (tester) async {
    fakes.notifications.granted = false;
    await open(tester);

    await tap(tester, 'Choose apps');
    expect(find.text('Notification access'), findsOneWidget);
    expect(find.text('ASKED WHEN YOU TURN ON MESSAGE ALERTS'), findsOneWidget);
    expect(fakes.notifications.opened, 0);
    await h.shoot(tester, 'alerts_perm_access');

    await tap(tester, 'Open Android settings');
    expect(fakes.notifications.opened, 1);

    // Back from Android's settings without the access: nothing moves.
    await resume(tester);
    expect(find.text('Notification access'), findsOneWidget);

    fakes.notifications.granted = true;
    await resume(tester);
    expect(find.text('Notification access'), findsNothing);
    expect(find.text('Signal'), findsOneWidget);
    expect(alerts.messagesEnabled, isFalse);

    await tap(tester, 'Signal');
    await tap(tester, 'WhatsApp');
    expect(alerts.allowedPackages, {'org.thoughtcrime.securesms', 'com.whatsapp'});
    expect(alerts.messagesEnabled, isTrue);
    expect(find.textContaining("Only the app's name is read."), findsOneWidget);
    await h.shoot(tester, 'alerts_apps');

    await tap(tester, 'Signal');
    expect(alerts.messagesEnabled, isTrue);
    await tap(tester, 'WhatsApp');
    expect(alerts.allowedPackages, isEmpty);
    expect(alerts.messagesEnabled, isFalse, reason: 'no app left to alert for');
  });

  testWidgets('notification access, light', (tester) async {
    fakes.notifications.granted = false;
    await open(tester, light: true);
    await tap(tester, 'Choose apps');
    await h.shoot(tester, 'alerts_perm_access_light');
  });

  testWidgets('with access the list of apps opens at once, and Alerts counts the picks', (
    tester,
  ) async {
    await alerts.setAppAllowed('org.thoughtcrime.securesms', true);
    await alerts.setMessagesEnabled(true);
    await open(tester);
    expect(find.text('On for 1 app.'), findsOneWidget);

    await tap(tester, 'Choose apps');
    expect(find.text('Notification access'), findsNothing);
    expect(toggled(tester, 'Signal'), isTrue);
    expect(toggled(tester, 'Telegram'), isFalse);

    fakes.notifications.granted = false;
    await resume(tester);
    await tester.tap(find.byType(OhIconButton).last);
    await h.settle(tester);
    expect(find.textContaining('message alerts are paused'), findsOneWidget);
  });

  testWidgets('"Not now" on notification access opens no list', (tester) async {
    fakes.notifications.granted = false;
    await open(tester);
    await tap(tester, 'Choose apps');
    await tap(tester, 'Not now');

    expect(find.text('Alerts'), findsOneWidget);
    expect(find.text('Signal'), findsNothing);
    expect(fakes.notifications.opened, 0);
  });

  testWidgets('rain and the two notifications follow their switches', (tester) async {
    await open(tester);

    await tap(tester, 'Rain ahead');
    expect(alerts.rainEnabled, isTrue);
    await tap(tester, 'Rain ahead');
    expect(alerts.rainEnabled, isFalse);

    await tap(tester, 'Low battery');
    expect(alerts.lowBatteryEnabled, isFalse);
    await tap(tester, 'Halo status');
    expect(alerts.ongoingEnabled, isFalse);
    expect(fakes.permissions.notifyRequests, 0);
  });

  testWidgets('a notification switch asks for the permission to post', (tester) async {
    fakes.permissions
      ..notify = false
      ..grantWhenAsked = false;
    await open(tester);
    expect(
      toggled(tester, 'Low battery'),
      isFalse,
      reason: 'on by default, but Android would not show it',
    );

    await tap(tester, 'Low battery');
    expect(fakes.permissions.notifyRequests, 1);
    expect(toggled(tester, 'Low battery'), isFalse);
    expect(find.textContaining("Android keeps OpenHalo's notifications off."), findsOneWidget);
    await h.shoot(tester, 'alerts_notifications_refused');

    fakes.permissions.grantWhenAsked = true;
    await tap(tester, 'Low battery');
    expect(fakes.permissions.notifyRequests, 2);
    expect(toggled(tester, 'Low battery'), isTrue);
    expect(toggled(tester, 'Halo status'), isTrue);
    expect(find.textContaining("Android keeps OpenHalo's notifications off."), findsNothing);
  });

  testWidgets('every screen holds at 200% text on a small phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    fakes.permissions.phone = false;
    fakes.notifications.granted = false;
    await open(tester);
    tester.view.physicalSize = const Size(640, 1136);
    await h.settle(tester);
    await h.shoot(tester, 'alerts_main_large_text');

    await tap(tester, 'Incoming calls');
    expect(find.text('Phone calls'), findsOneWidget);
    await tap(tester, 'Not now');

    await tap(tester, 'Choose apps');
    expect(find.text('Notification access'), findsOneWidget);
    fakes.notifications.granted = true;
    await resume(tester);
    expect(find.text('Choose apps'), findsOneWidget);
    await h.shoot(tester, 'alerts_apps_large_text');
  });
}
