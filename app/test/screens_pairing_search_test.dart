// The pairing flow while it searches and connects, and when the halo is out of range.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/halo/data/halo_link.dart';
import 'package:openhalo/halo/data/halo_store.dart';
import 'package:openhalo/halo/halo_connection.dart' show HaloPhase;
import 'package:openhalo/halo/halo_controller.dart';
import 'package:openhalo/ui/features/pairing/views/pairing_flow.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/goldens.dart';
import 'support/harness.dart';
import 'support/pairing_samples.dart';
import 'support/pairing_screen_rig.dart';

void main() {
  usePairingScreens();

  testWidgets('searching, the explanation while it goes on, and nothing found', (tester) async {
    final scanner = FakeHaloScanner()..hold = true;
    final h = Harness(settings: await onboardedSettings(), scanner: scanner);
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow());

    expect(scanner.scanning, isTrue);
    expect(find.text('Looking for\nyour halo'), findsOneWidget);
    expect(find.text('Searching…'), findsOneWidget);
    await h.shoot(tester, 'pairing_searching');

    await tester.tap(find.text("It isn't showing up"));
    await h.settle(tester);
    expect(find.text('Nothing nearby yet'), findsOneWidget);
    expect(find.text('Still searching quietly in the background'), findsOneWidget);
    expect(find.text('The battery is empty'), findsOneWidget);
    expect(find.text('The alarm is on standby'), findsOneWidget);
    await h.shoot(tester, 'pairing_not_found');

    // The search ends with nothing: the explanation stays, and a retry finds the device.
    await scanner.stop();
    await h.settle(tester);
    expect(find.text('Nothing nearby yet'), findsOneWidget);
    scanner
      ..hold = false
      ..results = const [nearHalo];
    await tester.tap(find.text('Search again'));
    await h.settle(tester);
    expect(find.text('One device is in range.'), findsOneWidget);
  });

  testWidgets('connecting shows the device, and cancel returns to the search', (tester) async {
    final never = Completer<HaloLink>();
    final halo = HaloController(store: TransientHaloStore(), connector: (id) => never.future);
    addTearDown(halo.dispose);
    await showPairing(
      tester,
      halo: halo,
      settings: await onboardedSettings(),
      scanner: FakeHaloScanner(results: const [nearHalo]),
    );

    await tester.tap(find.text(nearLabel));
    await settle(tester);
    expect(halo.phase, HaloPhase.connecting);
    expect(find.text('Saying hello'), findsOneWidget);
    expect(find.textContaining('Connecting to $nearLabel.'), findsOneWidget);
    await shootScreen(tester, 'pairing_connecting');

    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(halo.phase, HaloPhase.unpaired);
    expect(find.text('There you are'), findsOneWidget);
  });

  testWidgets('out of range: retry, the failure, trying again by itself, forgetting', (
    tester,
  ) async {
    final store = TransientHaloStore()
      ..halo = SavedHalo(id: nearHalo.id, name: 'Commuter', password: 'p' * 32);
    final halo = HaloController(
      store: store,
      connector: (id) async => throw Sh2LinkException('out of range'),
    );
    addTearDown(halo.dispose);
    await halo.load();
    await showPairing(tester, halo: halo);

    expect(halo.phase, HaloPhase.disconnected);
    expect(find.text('Commuter'), findsOneWidget);
    expect(find.text('Out of range'), findsOneWidget);
    expect(find.text('Your halo is out of reach'), findsOneWidget);
    expect(find.text('Trying again by itself'), findsNothing);
    await shootScreen(tester, 'pairing_err_out_of_range');

    await tester.tap(find.text('Look for it now'));
    await settle(tester);
    expect(halo.phase, HaloPhase.disconnected);
    expect(find.text('out of range'), findsOneWidget);
    await shootScreen(tester, 'pairing_err_out_of_range_failed');

    await tester.tap(dismissButton);
    await settle(tester);
    expect(halo.error, isNull);
    expect(find.text('out of range'), findsNothing);

    // Forgetting sits behind a confirmation.
    await tester.tap(find.text('Forget this halo'));
    await settle(tester);
    expect(find.text('Forget Commuter?'), findsOneWidget);
    await tester.tap(find.text('Keep it'));
    await settle(tester);
    expect(store.halo, isNotNull);

    await tester.tap(find.text('Forget this halo'));
    await settle(tester);
    await tester.tap(find.text('Forget this halo').last);
    await settle(tester);
    expect(halo.phase, HaloPhase.unpaired);
    expect(store.halo, isNull);
    expect(find.text('Find my halo'), findsOneWidget);
  });

  testWidgets('out of range with automatic attempts says so', (tester) async {
    final store = TransientHaloStore()
      ..halo = SavedHalo(id: nearHalo.id, name: 'Commuter', password: 'p' * 32);
    final halo = HaloController(
      store: store,
      connector: (id) async => throw Sh2LinkException('out of range'),
      autoReconnect: true,
      // The quiet attempts of the launch go by at once; the one after them waits.
      retryDelays: const [Duration.zero, Duration.zero, Duration.zero, Duration(hours: 1)],
    );
    await halo.load();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(halo.phase, HaloPhase.disconnected);
    expect(halo.error, isNull, reason: 'a failed automatic attempt shows no banner');
    await showPairing(tester, halo: halo);

    expect(halo.retrying, isTrue);
    expect(find.text('Trying again by itself'), findsOneWidget);
    expect(find.textContaining('It reconnects by itself'), findsOneWidget);
    await shootScreen(tester, 'pairing_err_out_of_range_retrying');

    await tester.pumpWidget(const SizedBox());
    halo.dispose();
  });
}
