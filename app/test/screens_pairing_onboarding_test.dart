// The pairing flow from first launch to the search, the demo, the light theme and large text.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/core/permissions.dart';
import 'package:openhalo/halo/data/halo_scan.dart';
import 'package:openhalo/halo/data/halo_store.dart';
import 'package:openhalo/halo/halo_connection.dart' show HaloPhase;
import 'package:openhalo/halo/halo_controller.dart';
import 'package:openhalo/ui/core/design_system.dart';
import 'package:openhalo/ui/features/pairing/views/pairing_flow.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/harness.dart';
import 'support/pairing_samples.dart';
import 'support/pairing_screen_rig.dart';

void main() {
  usePairingScreens();

  testWidgets('first launch: welcome, one permission per step, search, pairing', (tester) async {
    final h = Harness(scanner: FakeHaloScanner(results: const [nearHalo, farHalo]));
    addTearDown(h.dispose);
    h.permissions.granted.clear();
    await h.show(tester, const PairingFlow());

    expect(find.text('Your halo\nstill works.'), findsOneWidget);
    expect(find.text('Look around in demo mode'), findsOneWidget);
    await h.shoot(tester, 'pairing_welcome');

    await tester.tap(find.text('Find my halo'));
    await h.settle(tester);
    expect(h.settings.onboarded, isTrue);
    expect(find.text('SETTING UP · 1 OF 3'), findsOneWidget);
    expect(find.text('Nearby devices'), findsOneWidget);
    await h.shoot(tester, 'pairing_perm_bluetooth');

    await tester.tap(find.text('Allow nearby devices'));
    await h.settle(tester);
    expect(h.permissions.granted, contains(AppPermission.bluetooth));
    expect(find.text('Your location'), findsOneWidget);
    await h.shoot(tester, 'pairing_perm_location');

    await tester.tap(find.text('Not now'));
    await h.settle(tester);
    expect(h.permissions.granted, isNot(contains(AppPermission.location)));
    expect(find.text('Notifications'), findsOneWidget);
    await h.shoot(tester, 'pairing_perm_notify');

    await tester.tap(find.text('Allow notifications'));
    await h.settle(tester);
    expect(h.permissions.granted, contains(AppPermission.notifications));

    // The search starts by itself and lists what it found, closest first.
    expect(find.text('There you are'), findsOneWidget);
    expect(find.text('Two devices are in range. The closest is first.'), findsOneWidget);
    expect(find.text(nearLabel), findsOneWidget);
    expect(find.text('Very close · strong signal'), findsOneWidget);
    expect(find.text('A few metres away · weaker signal'), findsOneWidget);
    expect(find.byType(SignalBars), findsNWidgets(2));
    await h.shoot(tester, 'pairing_found');

    await tapLive(tester, find.text(nearLabel), done: () => h.halo.phase == HaloPhase.ready);
    expect(h.halo.phase, HaloPhase.ready);
    expect(h.halo.justPaired, isTrue);
    expect(h.store.halo!.id, nearHalo.id);
    expect(h.scanner.scanning, isFalse);
    expect(find.text('Welcome back.'), findsOneWidget);
    await h.shoot(tester, 'pairing_paired');

    await tester.tap(find.text('Take a look'));
    await h.settle(tester);
    expect(h.halo.justPaired, isFalse);
  });

  testWidgets('permissions already granted are not asked for again', (tester) async {
    final h = Harness(scanner: FakeHaloScanner(results: const [nearHalo]));
    addTearDown(h.dispose);
    h.permissions.granted.remove(AppPermission.location);
    await h.show(tester, const PairingFlow());

    await tester.tap(find.text('Find my halo'));
    await h.settle(tester);
    expect(find.text('SETTING UP · 1 OF 1'), findsOneWidget);
    expect(find.text('Your location'), findsOneWidget);

    await tester.tap(find.text('Allow location'));
    await h.settle(tester);
    expect(find.text('One device is in range.'), findsOneWidget);
  });

  testWidgets('without the Bluetooth permission the search offers it again', (tester) async {
    final h = Harness(
      settings: await onboardedSettings(),
      scanner: FakeHaloScanner(results: const [nearHalo]),
    );
    addTearDown(h.dispose);
    h.permissions.granted.remove(AppPermission.bluetooth);
    h.permissions.allow = false;
    await h.show(tester, const PairingFlow());

    expect(find.text('BEFORE SEARCHING'), findsOneWidget);
    expect(find.text('There you are'), findsNothing);

    // Android refuses without asking: the way on is the system settings.
    await tester.tap(find.text('Allow nearby devices'));
    await h.settle(tester);
    expect(find.text('Open Android settings'), findsOneWidget);

    h.permissions.granted.add(AppPermission.bluetooth);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await h.settle(tester);
    expect(find.text('There you are'), findsOneWidget);
  });

  testWidgets('Bluetooth off: the button turns it on and the search starts', (tester) async {
    final scanner = FakeHaloScanner(
      results: const [nearHalo],
      bluetooth: BluetoothAvailability.off,
    );
    final h = Harness(settings: await onboardedSettings(), scanner: scanner);
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow());

    expect(find.text('Bluetooth is off'), findsOneWidget);
    await h.shoot(tester, 'pairing_bt_off');

    await tester.tap(find.text('Turn on Bluetooth'));
    await h.settle(tester);
    expect(scanner.bluetooth, BluetoothAvailability.on);
    expect(find.text('There you are'), findsOneWidget);
  });

  testWidgets('the demo mode starts from Welcome', (tester) async {
    final h = Harness();
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow());

    await tapLive(
      tester,
      find.text('Look around in demo mode'),
      done: () => h.halo.demo && !h.halo.justPaired,
    );
    expect(h.halo.demo, isTrue);
    expect(h.halo.phase, HaloPhase.ready);
    expect(h.halo.justPaired, isFalse);
    expect(find.text('Welcome back.'), findsNothing);
  });

  testWidgets('Back from the search returns to Welcome, and the search can start again', (
    tester,
  ) async {
    final scanner = FakeHaloScanner()..hold = true;
    final h = Harness(settings: await onboardedSettings(), scanner: scanner);
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow());
    expect(find.text('Searching…'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await h.settle(tester);
    expect(find.text('Find my halo'), findsOneWidget);
    expect(find.text('Look around in demo mode'), findsOneWidget);
    expect(scanner.scanning, isFalse);

    await tester.tap(find.text('Find my halo'));
    await h.settle(tester);
    expect(find.text('Searching…'), findsOneWidget);
  });

  testWidgets('light theme', (tester) async {
    final h = Harness(scanner: FakeHaloScanner(results: const [nearHalo, farHalo]));
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow(), light: true);
    await h.shoot(tester, 'pairing_welcome_light');

    await tester.tap(find.text('Find my halo'));
    await h.settle(tester);
    expect(find.text('There you are'), findsOneWidget);
    await h.shoot(tester, 'pairing_found_light');
  });

  testWidgets('nothing overflows at 200 % text size', (tester) async {
    final halo = HaloController(
      store: TransientHaloStore(),
      connector: (id) async => throw Sh2LinkException('no'),
    );
    addTearDown(halo.dispose);
    final scanner = FakeHaloScanner();
    await showPairing(tester, halo: halo, scanner: scanner, textScale: 2);
    expect(find.text('Find my halo'), findsOneWidget);

    await tester.ensureVisible(find.text('Find my halo'));
    await tester.pump();
    await tester.tap(find.text('Find my halo'));
    await settle(tester);
    expect(find.text('Nothing nearby yet'), findsOneWidget);

    scanner.results = const [nearHalo, farHalo];
    await tester.ensureVisible(find.text('Search again'));
    await tester.pump();
    await tester.tap(find.text('Search again'));
    await settle(tester);
    expect(find.text('There you are'), findsOneWidget);
  });
}
