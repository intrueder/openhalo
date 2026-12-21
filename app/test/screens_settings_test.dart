// Settings and the screens under it, on a simulated device.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/app/routes.dart';
import 'package:openhalo/core/version.dart' show appVersion;
import 'package:openhalo/halo/halo_connection.dart' show HaloPhase;
import 'package:openhalo/halo/halo_controller.dart';
import 'package:openhalo/halo/halo_log.dart' show logText;
import 'package:openhalo/halo/tap_shortcuts.dart' show HaloAction;
import 'package:openhalo/ui/core/design_system.dart';
import 'package:openhalo/ui/features/settings/views/about_screen.dart';
import 'package:openhalo/ui/features/settings/views/device_screen.dart';
import 'package:openhalo/ui/features/settings/views/display_tools_screen.dart';
import 'package:openhalo/ui/features/settings/views/live_log_screen.dart';
import 'package:openhalo/ui/features/settings/views/password_screen.dart';
import 'package:openhalo/ui/features/settings/views/settings_screen.dart';
import 'package:openhalo/ui/features/settings/views/tap_shortcuts_screen.dart';

import 'support/harness.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<Harness> open(
    WidgetTester tester,
    Widget screen, {
    bool light = false,
    bool links = true,
  }) async {
    final h = Harness.paired();
    if (links) {
      for (final route in [
        AppRoute.ringCards,
        AppRoute.alerts,
        AppRoute.dailyGoal,
        AppRoute.routes,
      ]) {
        h.screens[route] = (_) => OhPage(child: Text('Screen of ${route.name}'));
      }
    }
    await h.run(tester, () async {
      await h.halo.load();
      await h.halo.connect();
    });
    await h.show(tester, screen, light: light);
    return h;
  }

  /// Lets a command that a tap started travel to the simulated device and back.
  Future<void> exchange(WidgetTester tester, Harness h) async {
    for (var i = 0; i < 6; i++) {
      await h.run(tester, () async {});
    }
    await h.settle(tester, const Duration(milliseconds: 400));
  }

  Future<void> press(WidgetTester tester, Harness h, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await exchange(tester, h);
  }

  /// Stands in for the phone's clipboard; returns a reader of what it holds.
  String? Function() clipboard(WidgetTester tester) {
    String? held;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'Clipboard.setData') held = (call.arguments as Map)['text'] as String?;
      if (call.method == 'Clipboard.getData') return {'text': held};
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    return () => held;
  }

  for (final light in [false, true]) {
    testWidgets(
      'Settings lists the device, the features and the app choices${light ? ', light theme' : ''}',
      (tester) async {
        final h = await open(tester, const SettingsScreen(), light: light);
        expect(find.text('Commuter'), findsOneWidget);
        expect(find.textContaining('Connected · 82% · firmware'), findsOneWidget);
        for (final row in [
          'Ring cards',
          'Tap shortcuts',
          'Alerts',
          'Daily goal',
          'Routes',
          'Display tools',
        ]) {
          expect(find.text(row), findsOneWidget, reason: row);
        }
        await h.shoot(tester, light ? 'settings_main_light' : 'settings_main');
        if (light) {
          h.dispose();
          return;
        }

        await press(tester, h, find.text('Imperial · mi'));
        expect(h.settings.metric, isFalse);
        await press(tester, h, find.text('Vibrate before each turn'));
        expect(h.settings.turnVibration, isFalse);
        await press(tester, h, find.text('24-hour clock'));
        expect(h.settings.is24h, isFalse);

        await press(tester, h, find.text('Theme'));
        await h.settle(tester);
        await tester.tap(find.text('Light'));
        await h.settle(tester);
        expect(h.settings.themeMode, ThemeMode.light);

        await press(tester, h, find.text('Alerts'));
        await h.settle(tester);
        expect(find.text('Screen of alerts'), findsOneWidget);
        h.dispose();
      },
    );
  }

  testWidgets('Settings hides the rows of screens that are not there, and opens its own', (
    tester,
  ) async {
    final h = await open(tester, const SettingsScreen(), links: false);
    for (final row in ['Ring cards', 'Alerts', 'Daily goal', 'Routes']) {
      expect(find.text(row), findsNothing, reason: row);
    }
    await press(tester, h, find.text('About and credits'));
    await h.settle(tester);
    expect(find.byType(AboutScreen), findsOneWidget);
    h.dispose();
  });

  testWidgets('the device screen renames, syncs the clock and turns the device off', (
    tester,
  ) async {
    final h = await open(tester, const DeviceScreen());
    expect(find.text('SH2DEMO0001'), findsOneWidget);
    expect(find.text('…10:02'), findsOneWidget);
    expect(find.text('8 of 19'), findsOneWidget);
    await h.shoot(tester, 'settings_device');

    await tester.enterText(find.byType(TextField), 'Tourer');
    await h.settle(tester, const Duration(milliseconds: 300));
    await press(tester, h, find.text('Save name'));
    expect(h.device.commands, contains(equals([4, 2, ...'Tourer'.codeUnits])));
    expect(h.halo.saved!.name, 'Tourer');

    await press(tester, h, find.text('Touch sounds'));
    expect(h.device.commands.last, [2, 2, 40, 0]);
    expect(h.halo.saved!.touchSounds, isFalse);

    final before = h.device.commands.length;
    await press(tester, h, find.text('Sync clock'));
    expect(h.device.commands.length, before + 1);
    expect(find.text('Synced just now.'), findsOneWidget);

    await press(tester, h, find.text('Turn the device off'));
    await h.settle(tester);
    expect(
      h.device.commands,
      isNot(contains(equals([4, 4]))),
      reason: 'only after the confirmation',
    );
    await press(tester, h, find.text('Turn it off'));
    expect(h.device.commands, contains(equals([4, 4])));
    expect(h.halo.phase, HaloPhase.disconnected);
    h.dispose();
  });

  testWidgets('forgetting asks first and can clear the password of the device', (tester) async {
    final h = await open(tester, const DeviceScreen());
    await press(tester, h, find.text('Forget this device'));
    await h.settle(tester);
    expect(find.text('Forget on this phone only'), findsOneWidget);
    expect(h.halo.phase, HaloPhase.ready);
    await press(tester, h, find.text('Forget and clear its password'));
    expect(h.device.commands, contains(equals([0, 4])));
    expect(h.halo.phase, HaloPhase.unpaired);
    expect(h.store.halo, isNull);
    h.dispose();
  });

  testWidgets('tap shortcuts show the seven patterns and change what one does', (tester) async {
    final h = await open(tester, const TapShortcutsScreen());
    expect(find.byType(TapMarks), findsNWidgets(HaloController.tapPatterns.length + 1));
    expect(find.text('Toggle light'), findsOneWidget);
    expect(find.text('Next card'), findsOneWidget);
    await h.shoot(tester, 'settings_tap_shortcuts');

    expect(
      find.text('Short'),
      findsNothing,
      reason: 'the marks say it; the name is for screen readers',
    );
    await tester.tap(find.text('Nothing').first);
    await h.settle(tester);
    await tester.tap(find.text('Show battery').last);
    await h.settle(tester);
    expect(h.halo.shortcut('s'), HaloAction.battery);
    expect(find.text('Show battery'), findsNWidgets(2));

    await tester.tap(find.text('Next card'));
    await h.settle(tester);
    expect(find.text('Nothing'), findsNWidgets(2), reason: 'the fixed row opens nothing');
    h.dispose();
  });

  testWidgets('display tools send their commands', (tester) async {
    final h = await open(tester, const DisplayToolsScreen());
    expect(find.text('Nothing sent yet'), findsOneWidget);
    await press(tester, h, find.text('Battery'));
    expect(h.device.commands.last, [1, 31]);
    expect(find.text('82%'), findsOneWidget);
    // Shot with the battery in the preview: the clock would differ on every run.
    await h.shoot(tester, 'settings_display_tools');

    await press(tester, h, find.text('Clock'));
    expect(h.device.commands.last.take(2), [1, 28]);
    expect(find.text('clock'), findsOneWidget);
    await press(tester, h, find.text('Logo'));
    expect(h.device.commands.last, [1, 0]);
    await press(tester, h, find.text('Touch tutorial'));
    expect(h.device.commands.last, [1, 37]);
    await press(tester, h, find.text('Touch sounds'));
    expect(h.device.commands.last, [2, 2, 40, 0]);

    await press(tester, h, find.text('Progress ring'));
    final progress = h.device.commands.last;
    expect(progress.take(2), [1, 5]);
    expect(progress[10], DisplayToolsScreen.progressPercent);
    // The ring is switched off again four seconds later.
    await h.settle(tester, const Duration(seconds: 5));
    await exchange(tester, h);
    expect(h.device.commands.last, [1, 6]);
    h.dispose();
  });

  testWidgets('the password stays hidden until asked for, and can be copied', (tester) async {
    final held = clipboard(tester);
    final h = await open(tester, const PasswordScreen());
    expect(find.bySemanticsLabel('Password hidden'), findsOneWidget);
    expect(find.text('pppp'), findsNothing);
    await h.shoot(tester, 'settings_password');

    await tester.tap(find.text('Show'));
    await h.settle(tester, const Duration(milliseconds: 300));
    expect(find.text('pppp'), findsNWidgets(8));
    await tester.pump(PasswordScreen.revealFor);
    await tester.pump();
    expect(find.text('pppp'), findsNothing, reason: 'it hides again by itself');

    await tester.tap(find.text('Copy'));
    await h.settle(tester, const Duration(milliseconds: 300));
    expect(held(), 'p' * 32);
    expect(find.text('Copied'), findsOneWidget);
    await tester.pump(PasswordScreen.clipboardFor);
    await h.settle(tester, const Duration(milliseconds: 300));
    expect(held(), '', reason: 'the copy is cleared after a minute');
    h.dispose();
  });

  testWidgets('the live log shows the traffic without the password', (tester) async {
    final held = clipboard(tester);
    final h = await open(tester, const LiveLogScreen());
    expect(h.halo.log, isNotEmpty);
    final secret = List.filled(8, '70').join(' ');
    expect(h.halo.log.map(logText).where((line) => line.contains(secret)), isEmpty);
    expect(find.byType(ListView), findsOneWidget);
    await h.shoot(tester, 'settings_live_log');

    await tester.tap(find.text('Copy log'));
    await h.settle(tester, const Duration(milliseconds: 300));
    expect(held(), contains(' tx '));
    expect(held(), isNot(contains(secret)));

    final lines = h.halo.log.length;
    await tester.tap(find.text('Pause'));
    await h.run(tester, h.halo.refresh);
    expect(h.halo.log.length, greaterThan(lines));
    expect(find.text('Resume'), findsOneWidget);

    await tester.tap(find.text('Problems only'));
    await h.settle(tester, const Duration(milliseconds: 300));
    expect(find.text('No problems so far.'), findsOneWidget);
    h.dispose();
  });

  testWidgets('About names the version and whose work the app stands on', (tester) async {
    final h = await open(tester, const AboutScreen());
    expect(appVersion, '0.3.5');
    for (final text in [
      'Version 0.3.5 · for SmartHalo 2',
      'open-rehalo',
      'by cyberlynx33',
      'by smarthalo-community',
      'Instrument Sans',
      'Barlow Semi Condensed',
      '© OpenStreetMap contributors',
      'Photon by Komoot',
      'Valhalla by FOSSGIS',
      'Open-Meteo',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('kperdlich/SmartHalo'), findsNothing);
    expect(find.text('Live log'), findsNothing);
    await h.shoot(tester, 'settings_about');

    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('Version 0.3.5 · for SmartHalo 2'));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await h.settle(tester);
    expect(h.settings.developerTools, isTrue);
    await tester.scrollUntilVisible(find.text('Demo mode'), 200);
    expect(find.text('Live log'), findsOneWidget);
    h.dispose();
  });

  testWidgets('Settings and the device screen hold at twice the text size on a small phone', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final h = await open(tester, const SettingsScreen());
    tester.view.physicalSize = const Size(640, 1136);
    await h.settle(tester);
    expect(tester.takeException(), isNull);
    await press(tester, h, find.text('Commuter'));
    await h.settle(tester);
    expect(find.byType(DeviceScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    h.dispose();
  });
}
