import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/app/app.dart';
import 'package:openhalo/app/composition_root.dart';
import 'package:openhalo/app/routes.dart';
import 'package:openhalo/halo/halo_connection.dart' show HaloPhase;
import 'package:openhalo/nav/halo_port.dart';
import 'package:openhalo/nav/nav_controller.dart';
import 'package:openhalo/ui/features/home/views/home_screen.dart';
import 'package:openhalo/ui/features/pairing/views/pairing_flow.dart';
import 'package:openhalo/ui/features/settings/views/settings_screen.dart';

import 'support/harness.dart';
import 'support/nav_fakes.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets(
    'the app shows Home while the device answers and falls back to pairing when it is gone',
    (tester) async {
      tester.view.physicalSize = const Size(824, 1830);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final h = Harness.paired();
      final nav = NavController(
        halo: ControllerPort(h.halo),
        routing: FakeRouting(),
        location: FakeLocation(),
        settings: h.settings,
      );
      // The services own the harness's device, so they dispose it with the rest.
      final services = AppServices(
        halo: h.halo,
        settings: h.settings,
        scanner: h.scanner,
        permissions: h.permissions,
        nav: nav,
      );
      addTearDown(services.dispose);
      await h.run(tester, () => h.halo.load());
      await tester.pumpWidget(
        OpenHaloApp(
          services: services,
          screens: {AppRoute.settings: (_) => const SettingsScreen()},
        ),
      );
      await h.settle(tester);
      expect(find.byType(PairingFlow), findsOneWidget);

      await h.run(tester, () => h.halo.connect());
      await h.settle(tester);
      expect(h.halo.phase, HaloPhase.ready);
      expect(find.byType(HomeScreen), findsOneWidget);

      // A screen above Home closes when the device goes away.
      await tester.tap(find.bySemanticsLabel('Settings'));
      await h.settle(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      await h.run(tester, () => h.halo.disconnect());
      await h.settle(tester);
      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.byType(PairingFlow), findsOneWidget);
    },
  );
}
