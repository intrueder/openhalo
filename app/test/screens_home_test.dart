// Home, its sheets and the tap code, on a simulated device.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/app/app_scope.dart';
import 'package:openhalo/app/routes.dart';
import 'package:openhalo/halo/halo_command.dart';
import 'package:openhalo/halo/halo_controller.dart';
import 'package:openhalo/ui/core/design_system.dart';
import 'package:openhalo/ui/core/halo/halo_painter.dart';
import 'package:openhalo/ui/core/halo/halo_widgets.dart';
import 'package:openhalo/ui/core/theme/tokens.dart';
import 'package:openhalo/ui/features/home/views/home_screen.dart';
import 'package:openhalo/ui/features/home/views/tap_code.dart';
import 'package:openhalo/ui/features/home/views/text_screen.dart';
import 'package:openhalo/ui/features/settings/views/settings_screen.dart';

import 'support/harness.dart';

/// A controller whose last command was refused, which the simulated device cannot do.
class _RefusingHalo extends HaloController {
  _RefusingHalo(Harness h)
    : super(store: h.store, connector: (id) async => MockLink(h.device), settings: h.settings);

  bool _failing = false;
  int cleared = 0;

  void fail() {
    _failing = true;
    notifyListeners();
  }

  @override
  HaloCommand? get refused => _failing ? HaloCommand.alarm : super.refused;

  @override
  String? get error => _failing ? 'alarmConfigure: device answered FAIL' : super.error;

  @override
  void clearError() {
    _failing = false;
    cleared++;
    super.clearError();
  }
}

void main() {
  setUpAll(loadAppFonts);

  /// Connects and shows [screen]. The destination link stands in for the screen of its owner.
  Future<Harness> open(
    WidgetTester tester, {
    Harness? harness,
    Widget screen = const HomeScreen(),
    bool light = false,
    bool destination = true,
  }) async {
    final h = harness ?? Harness.paired();
    if (destination) {
      h.screens[AppRoute.destination] = (_) => const OhPage(child: Text('Destination screen'));
    }
    await h.run(tester, () async {
      await h.halo.load();
      await h.halo.connect();
    });
    await h.show(tester, screen, light: light);
    return h;
  }

  /// Lets a command that a tap started travel to the simulated device and back: its replies
  /// arrive in real time, the app's reactions in the test's own time.
  Future<void> exchange(WidgetTester tester, Harness h) async {
    for (var i = 0; i < 6; i++) {
      await h.run(tester, () async {});
    }
    await h.settle(tester, const Duration(milliseconds: 400));
  }

  Future<void> press(WidgetTester tester, Harness h, Finder target) async {
    await tester.tap(target);
    await exchange(tester, h);
  }

  testWidgets('Home shows the device and switches the light', (tester) async {
    final h = await open(tester);
    for (final text in ['Commuter', 'Connected', '82 %', 'BATTERY', 'Ready to ride', 'Where to?']) {
      expect(find.text(text, findRichText: true), findsOneWidget, reason: text);
    }
    await h.shoot(tester, 'home_main');

    await press(tester, h, find.text('Light'));
    expect(h.device.commands, contains(equals([1, 4, 1, 0])));
    expect(find.text('Front light on, steady'), findsOneWidget);

    await press(tester, h, find.text('Light'));
    expect(h.device.commands, contains(equals([1, 4, 0, 0])));
    expect(find.text('Ready to ride'), findsOneWidget);
    h.dispose();
  });

  testWidgets('Home in the light theme, front light on', (tester) async {
    final harness = Harness.paired()..device.lightOn = true;
    final h = await open(tester, harness: harness, light: true);
    expect(find.text('Front light on, steady'), findsOneWidget);
    await h.shoot(tester, 'home_main_light');
    h.dispose();
  });

  testWidgets('horn, chime, and the ways out of Home', (tester) async {
    final h = await open(tester);
    await press(tester, h, find.text('Horn'));
    expect(h.device.commands.last.take(4), [2, 0, 100, 0]);
    await press(tester, h, find.text('Chime'));
    expect(h.device.commands.last.take(4), [2, 0, 50, 0]);

    await tester.tap(find.text('Where to?'));
    await h.settle(tester);
    expect(find.text('Destination screen'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await h.settle(tester);

    await tester.tap(find.bySemanticsLabel('Settings'));
    await h.settle(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    h.dispose();
  });

  testWidgets('without a destination screen there is no "Where to?"', (tester) async {
    final h = await open(tester, destination: false);
    expect(find.text('Where to?'), findsNothing);
    h.dispose();
  });

  for (final light in [false, true]) {
    testWidgets('the light sheet sets mode, brightness and auto${light ? ', light theme' : ''}', (
      tester,
    ) async {
      final harness = Harness.paired()..device.lightOn = true;
      final h = await open(tester, harness: harness, light: light);
      await tester.longPress(find.text('Light'));
      await h.settle(tester, const Duration(seconds: 2));
      expect(find.text('Front light'), findsOneWidget);
      expect(find.text('On, steady'), findsOneWidget);
      final halos = tester
          .widgetList<CustomPaint>(
            find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is HaloPainter),
          )
          .map((w) => (w.foregroundPainter! as HaloPainter).frame.rect.width);
      expect(halos, contains(closeTo(240, 1)), reason: 'the sheet has its own halo');
      await h.shoot(tester, light ? 'home_light_sheet_light' : 'home_light_sheet');
      if (light) {
        h.dispose();
        return;
      }

      await press(tester, h, find.text('Blinking'));
      expect(
        h.device.commands,
        contains(equals([1, 16, 1, 100, 0])),
        reason: 'the form that lifts the blink lock',
      );
      expect(h.halo.lightMode.name, 'blinking');
      expect(find.text('On, blinking'), findsOneWidget);

      await press(tester, h, find.byType(OhSlider));
      expect(h.device.commands.last.take(4), [1, 16, 1, 55]);
      expect(h.halo.lightBrightness, 55);
      expect(find.text('55%'), findsOneWidget);

      await press(tester, h, find.text('Only while moving'));
      expect(h.halo.saved!.lightAuto, isTrue);
      expect(h.device.commands, contains(equals([1, 4, 1, 1])));

      await press(tester, h, find.text('Front light'));
      expect(h.device.commands, contains(equals([1, 4, 0, 1])));
      h.dispose();
    });
  }

  testWidgets('the alarm sheet arms, sets the sensitivity and plays only the warning', (
    tester,
  ) async {
    final h = await open(tester, harness: Harness.paired(alarmArmed: true, tapCode: 'SSLSL'));
    expect(h.device.alarmArmed, isTrue);
    await tester.tap(find.text('Alarm'));
    await h.settle(tester, const Duration(seconds: 2));
    const armedText = 'Armed. Tap your code on the device to disarm.';
    expect(find.text(armedText), findsOneWidget);
    await h.shoot(tester, 'home_alarm_sheet');

    await press(tester, h, find.text('Vigilant'));
    expect(h.device.alarmVigilant, isTrue);

    await press(tester, h, find.text('Try the alarm'));
    expect(h.device.commands.last, [1, 25, 3, 30], reason: 'the warning, never the siren');
    expect(
      h.device.commands.any((c) => c.length >= 3 && c[0] == 1 && c[1] == 25 && c[2] == 4),
      isFalse,
    );

    await press(tester, h, find.text(armedText));
    expect(h.device.alarmArmed, isFalse);
    expect(h.halo.saved!.alarmArmed, isFalse);
    expect(find.text('Off'), findsOneWidget);
    h.dispose();
  });

  testWidgets('arming without a tap code asks for one first', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('Alarm'));
    await h.settle(tester, const Duration(seconds: 2));
    final before = h.device.commands.length;
    await tester.tap(find.text('Off. Choose a tap code to arm it.'));
    await h.settle(tester, const Duration(seconds: 2));
    expect(find.text('Tap your code'), findsOneWidget);
    expect(h.device.commands.length, before);
    h.dispose();
  });

  for (final light in [false, true]) {
    testWidgets(
      'a tap code tapped on the phone is saved and arms the alarm${light ? ', light theme' : ''}',
      (tester) async {
        final h = await open(tester, screen: const TapCodeScreen(arm: true), light: light);
        final pad = find.text('Tap here');
        Future<void> hold() async {
          final gesture = await tester.startGesture(tester.getCenter(pad));
          await tester.pump(const Duration(milliseconds: 400));
          await gesture.up(timeStamp: const Duration(milliseconds: 400));
          await tester.pump();
        }

        await tester.tap(pad);
        await tester.tap(pad);
        await hold();
        await h.settle(tester, const Duration(milliseconds: 300));
        expect(find.text('3 of 5 · 2 more', findRichText: true), findsOneWidget);
        await h.shoot(tester, light ? 'home_tap_record_light' : 'home_tap_record');
        if (light) {
          h.dispose();
          return;
        }

        await tester.tap(pad);
        await hold();
        await tester.tap(pad); // a sixth tap is ignored
        await h.settle(tester, const Duration(milliseconds: 300));
        expect(find.text('5 of 5 · that is your code', findRichText: true), findsOneWidget);

        await press(tester, h, find.text('Save code'));
        await h.settle(tester, const Duration(milliseconds: 1500));
        expect(h.halo.saved!.tapCode, 'SSLSL');
        expect(h.halo.saved!.alarmArmed, isTrue);
        expect(h.device.alarmArmed, isTrue);
        expect(find.byType(TapSavedScreen), findsOneWidget);
        expect(find.text('Short, short, long, short, long'), findsOneWidget);
        expect(find.textContaining('Playing · tap'), findsOneWidget);
        await h.shoot(tester, 'home_tap_saved');
        // The rhythm plays to its end before the test may finish.
        await h.settle(tester, const Duration(seconds: 5));
        expect(find.text('Your tap code'), findsOneWidget);
        h.dispose();
      },
    );
  }

  testWidgets('a tap code tapped on the device is captured, and shortcuts stay quiet meanwhile', (
    tester,
  ) async {
    final h = await open(tester, screen: const TapCodeScreen());
    expect(h.halo.captureTaps, isFalse);
    await tester.tap(find.text('On the device'));
    await h.settle(tester, const Duration(milliseconds: 400));
    expect(h.halo.captureTaps, isTrue);
    expect(find.text('Tap it on the device'), findsOneWidget);

    final before = h.device.commands.length;
    // Short then long: the pattern that sounds the horn when nobody listens.
    await h.run(tester, () async => h.device.push([0, 0x02, 2]));
    await tester.pump();
    expect(find.text('2 of 5 · 3 more', findRichText: true), findsOneWidget);
    expect(h.device.commands.length, before, reason: 'no shortcut ran');
    await h.settle(tester, const Duration(milliseconds: 500));
    await h.shoot(tester, 'home_tap_listen');

    await h.run(tester, () async => h.device.push([0, 0x04, 3]));
    await h.settle(tester, const Duration(milliseconds: 500));
    expect(find.text('5 of 5 · that is your code', findRichText: true), findsOneWidget);

    await press(tester, h, find.text('Save code'));
    await h.settle(tester, const Duration(seconds: 6));
    expect(h.halo.saved!.tapCode, 'SLSSL');
    expect(h.halo.saved!.alarmArmed, isFalse, reason: 'saving a code does not arm by itself');
    expect(find.byType(TapCodeScreen), findsNothing);
    expect(h.halo.captureTaps, isFalse, reason: 'shortcuts work again once the screen is gone');
    h.dispose();
  });

  testWidgets('the alarm recap shows how often it went off, until dismissed', (tester) async {
    final harness = Harness.paired(alarmArmed: true, tapCode: 'SSLSL')..device.alarmTriggers = 3;
    final h = await open(tester, harness: harness);
    expect(h.halo.alarmTriggers, 3);
    expect(find.text('The alarm went off 3 times while you were away'), findsOneWidget);
    expect(find.text('ALARMS WHILE AWAY'), findsOneWidget);
    expect(find.text('Light'), findsNothing);
    await h.shoot(tester, 'home_alarm_recap');

    await tester.tap(find.text('Got it'));
    await h.settle(tester);
    expect(h.halo.alarmTriggers, 0);
    expect(find.text('Ready to ride'), findsOneWidget);
    h.dispose();
  });

  testWidgets('a low battery says so', (tester) async {
    final h = await open(tester);
    h.device.battery = 15;
    await h.run(tester, h.halo.refresh);
    await h.settle(tester);
    expect(h.halo.lowBattery, isTrue);
    for (final text in ['15 %', 'BATTERY LOW', 'Connected · battery low', 'Time to plug it in']) {
      expect(find.text(text, findRichText: true), findsOneWidget, reason: text);
    }
    await h.shoot(tester, 'home_low_battery');
    h.dispose();
  });

  testWidgets('the demo mode is marked, reacts to simulated taps, and can be left', (tester) async {
    final h = Harness();
    await h.run(tester, h.halo.startDemo);
    await h.show(tester, const HomeScreen());
    expect(h.halo.demo, isTrue);
    for (final text in [
      'DEMO · NO DEVICE CONNECTED',
      'Demo Halo',
      'Simulated',
      'BATTERY, SIMULATED',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Where to?'), findsNothing);
    await h.shoot(tester, 'home_demo');

    final demo = h.halo.demoDevice!;
    await h.run(tester, () async => demo.push([0, 0x02, 2]));
    await exchange(tester, h);
    expect(demo.commands.last.take(3), [2, 0, 100], reason: 'short, long sounds the horn');
    demo.battery = 15;
    await h.run(tester, h.halo.refresh);
    await h.settle(tester);
    expect(find.text('15 %', findRichText: true), findsOneWidget);
    expect(find.text('DEMO · NO DEVICE CONNECTED'), findsOneWidget);

    await press(tester, h, find.text('Leave demo'));
    expect(h.halo.demo, isFalse);
    h.dispose();
  });

  testWidgets('a refused command shows what happened and can be put away', (tester) async {
    final h = Harness.paired();
    final halo = _RefusingHalo(h);
    await h.run(tester, () async {
      await halo.load();
      await halo.connect();
    });
    tester.view.physicalSize = const Size(824, 1830);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        halo: halo,
        settings: h.settings,
        scanner: h.scanner,
        permissions: h.permissions,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ohTheme(Oh.dark),
          builder: (context, child) => HaloStage(child: child!),
          home: const HomeScreen(),
        ),
      ),
    );
    await h.settle(tester);
    expect(find.text('Ready to ride'), findsOneWidget);

    halo.fail();
    await h.settle(tester);
    expect(find.text("The alarm wasn't armed"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Ready to ride'), findsNothing);
    await h.shoot(tester, 'home_err_refused');

    await tester.tap(find.bySemanticsLabel('Dismiss'));
    await h.settle(tester);
    expect(halo.cleared, 1);
    expect(find.text("The alarm wasn't armed"), findsNothing);
    expect(find.text('Ready to ride'), findsOneWidget);
    halo.dispose();
    h.dispose();
  });

  testWidgets('a text for the display loses what the display cannot draw, then is sent', (
    tester,
  ) async {
    final h = await open(tester, screen: const HomeTextScreen());
    await tester.enterText(find.byType(TextField), 'Back in 5 min 😀Ж');
    await h.settle(tester, const Duration(milliseconds: 300));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Back in 5 min ');
    expect(find.text('14 of 18'), findsOneWidget);
    await h.shoot(tester, 'home_text');

    await tester.tap(find.text('Hello'));
    await h.settle(tester, const Duration(milliseconds: 300));
    expect(find.text('5 of 18'), findsOneWidget);
    await press(tester, h, find.text('Show on the device'));
    final command = h.device.commands.last;
    expect(command.take(2), [1, 7]);
    expect(String.fromCharCodes(command.skip(command.length - 6).take(5)), 'Hello');
    h.dispose();
  });

  testWidgets('Home holds at twice the text size on a small phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final h = await open(tester);
    tester.view.physicalSize = const Size(640, 1136);
    await h.settle(tester);
    expect(tester.takeException(), isNull);
    // The controls are below the fold at this size; they must still be reachable.
    await tester.ensureVisible(find.text('Light'));
    await h.settle(tester);
    await tester.longPress(find.text('Light'));
    await h.settle(tester, const Duration(seconds: 2));
    expect(find.text('Front light'), findsOneWidget);
    expect(tester.takeException(), isNull);
    h.dispose();
  });
}
