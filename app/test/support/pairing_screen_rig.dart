// Helpers for the widget tests of the pairing flow, which run against the simulated device.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/app/app_scope.dart';
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/halo/data/halo_scan.dart';
import 'package:openhalo/halo/halo_controller.dart';
import 'package:openhalo/ui/core/design_system.dart';
import 'package:openhalo/ui/core/halo/halo_widgets.dart';
import 'package:openhalo/ui/core/theme/tokens.dart';
import 'package:openhalo/ui/features/pairing/views/pairing_flow.dart';

import 'harness.dart';

/// Pumps a frame every 50 ms for [time].
Future<void> settle(WidgetTester tester, [Duration time = const Duration(seconds: 1)]) async {
  for (var elapsed = Duration.zero; elapsed < time; elapsed += const Duration(milliseconds: 50)) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Shows the flow on a controller the test built itself, on a 412 by 915 phone.
Future<void> showPairing(
  WidgetTester tester, {
  required HaloController halo,
  AppSettings? settings,
  HaloScanner? scanner,
  bool light = false,
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(824, 1830);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AppScope(
      halo: halo,
      settings: settings ?? AppSettings(MemoryStore()),
      scanner: scanner ?? FakeHaloScanner(),
      permissions: FakePermissionGate(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ohTheme(light ? Oh.bright : Oh.dark),
        builder: (context, child) => HaloStage(
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
        home: const PairingFlow(),
      ),
    ),
  );
  await settle(tester);
}

/// Taps something whose action talks to the simulated device, which needs real time.
/// Waits, for at most five seconds, until [done] says the work has finished.
Future<void> tapLive(WidgetTester tester, Finder finder, {bool Function()? done}) async {
  await tester.runAsync(() async {
    await tester.tap(finder);
    for (var i = 0; i < 100 && !(done?.call() ?? true); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await Future<void>.delayed(const Duration(milliseconds: 60));
  });
  await settle(tester);
}

Finder get dismissButton =>
    find.byWidgetPredicate((widget) => widget is OhIconButton && widget.label == 'Dismiss');

/// Loads the fonts, and fixes the clock of the flow for every test.
void usePairingScreens() {
  setUpAll(loadAppFonts);
  setUp(() => PairingFlow.now = () => DateTime(2026, 5, 3, 7, 52));
  tearDown(() => PairingFlow.now = DateTime.now);
}
