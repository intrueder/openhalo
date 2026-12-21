// The pairing flow with a halo locked by another app: recovery, or a typed password.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/halo/data/halo_store.dart';
import 'package:openhalo/halo/halo_connection.dart' show HaloPhase;
import 'package:openhalo/halo/halo_controller.dart';
import 'package:openhalo/ui/features/pairing/views/pairing_flow.dart';
import 'package:sh2_core/simulator.dart';

import 'support/goldens.dart';
import 'support/harness.dart';
import 'support/pairing_samples.dart';
import 'support/pairing_screen_rig.dart';

void main() {
  usePairingScreens();

  testWidgets('a locked device: confirm, erase, restart, finish by hand', (tester) async {
    final h = Harness(
      devicePassword: lockedPassword,
      settings: await onboardedSettings(),
      scanner: FakeHaloScanner(results: const [nearHalo]),
    );
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow());

    await tapLive(tester, find.text(nearLabel), done: () => h.halo.phase == HaloPhase.locked);
    expect(h.halo.phase, HaloPhase.locked);
    expect(find.text('RECOVERY · STEP 1 OF 3'), findsOneWidget);
    expect(find.text('Connected, but still locked to the old app'), findsOneWidget);

    // Nothing is erased before the user said the device is theirs.
    final erase = find.text('Erase the old pairing').last;
    await tapLive(tester, erase);
    expect(h.halo.phase, HaloPhase.locked);

    await tester.tap(find.text('This is my own SmartHalo'));
    await h.settle(tester);
    await h.shoot(tester, 'pairing_recover1');

    await tapLive(tester, erase, done: () => h.halo.phase == HaloPhase.awaitingReboot);
    expect(h.halo.phase, HaloPhase.awaitingReboot);
    expect(h.store.halo!.awaitingReboot, isTrue);
    expect(find.text('Now it needs a restart'), findsOneWidget);
    expect(find.text('Slow, no tools'), findsOneWidget);
    expect(find.text('Fast, needs a screwdriver'), findsOneWidget);
    // This controller does not look for the device by itself, and the screen does not claim so.
    expect(find.text('Watching for it'), findsNothing);

    await tester.tap(find.text('I restarted it'));
    await h.settle(tester);
    expect(find.text('RECOVERY · STEP 3 OF 3'), findsOneWidget);
    expect(find.text('One step left.'), findsOneWidget);
    await h.shoot(tester, 'pairing_recover3');

    // Before the restart the device still holds its old password.
    var tried = false;
    void watch() => tried = tried || h.halo.phase == HaloPhase.connecting;
    h.halo.addListener(watch);
    await tapLive(
      tester,
      find.text('Finish pairing'),
      done: () => tried && h.halo.phase == HaloPhase.awaitingReboot,
    );
    h.halo.removeListener(watch);
    expect(h.halo.phase, HaloPhase.awaitingReboot);
    expect(find.text('Still locked'), findsOneWidget);

    await h.run(tester, h.device.reboot);
    await tapLive(tester, find.text('Finish pairing'), done: () => h.halo.phase == HaloPhase.ready);
    expect(h.halo.phase, HaloPhase.ready);
    expect(h.halo.justRecovered, isTrue);
    expect(find.text('There it is.'), findsOneWidget);
    expect(find.text('Restart noticed at 07:52'), findsOneWidget);
    await h.shoot(tester, 'pairing_recover_noticed');

    await tester.tap(find.text('Go there now'));
    await h.settle(tester);
    expect(find.text('Welcome back.'), findsOneWidget);

    await tester.tap(find.text('Take a look'));
    await h.settle(tester);
    expect(h.halo.justPaired, isFalse);
    expect(h.store.halo!.awaitingReboot, isFalse);
  });

  testWidgets('a locked device can be left alone', (tester) async {
    final h = Harness(
      devicePassword: lockedPassword,
      settings: await onboardedSettings(),
      scanner: FakeHaloScanner(results: const [nearHalo]),
    );
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow());
    await tapLive(tester, find.text(nearLabel), done: () => h.halo.phase == HaloPhase.locked);
    expect(h.halo.phase, HaloPhase.locked);

    await tapLive(tester, find.text('Not now'), done: () => h.halo.phase == HaloPhase.unpaired);
    expect(h.halo.phase, HaloPhase.unpaired);
    expect(h.store.halo, isNull);
    expect(find.text('There you are'), findsOneWidget);
  });

  testWidgets('a locked device pairs with a typed password', (tester) async {
    final h = Harness(
      devicePassword: 'A7F29C',
      settings: await onboardedSettings(),
      scanner: FakeHaloScanner(results: const [nearHalo]),
    );
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow());
    await tapLive(tester, find.text(nearLabel), done: () => h.halo.phase == HaloPhase.locked);

    await tester.tap(find.text('I have the password'));
    await h.settle(tester);
    expect(find.text('Coming from another phone?'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.pump();
    await tapLive(tester, find.text('Pair with this password'), done: () => h.halo.error != null);
    expect(h.halo.phase, HaloPhase.locked);
    expect(find.text('The device did not accept that password.'), findsOneWidget);

    await tester.tap(dismissButton);
    await h.settle(tester);
    expect(h.halo.error, isNull);
    expect(find.text('The device did not accept that password.'), findsNothing);

    await tester.enterText(find.byType(TextField), 'A7F2 9C');
    await tester.pump();
    await h.shoot(tester, 'pairing_password_enter');

    await tapLive(
      tester,
      find.text('Pair with this password'),
      done: () => h.halo.phase == HaloPhase.ready,
    );
    expect(h.halo.phase, HaloPhase.ready);
    expect(h.store.halo!.password, 'A7F29C');
    expect(find.text('Welcome back.'), findsOneWidget);
  });

  testWidgets('recovery with a controller that watches for the restart', (tester) async {
    final device = MockDevice(password: lockedPassword);
    final store = TransientHaloStore()
      ..halo = SavedHalo(
        id: nearHalo.id,
        name: 'SmartHalo 2',
        password: 'p' * 32,
        awaitingReboot: true,
      );
    for (final light in [false, true]) {
      final halo = HaloController(
        store: store,
        connector: (id) async => MockLink(device),
        autoReconnect: true,
        rebootPoll: const Duration(hours: 1),
      );
      await tester.runAsync(() async {
        await halo.load();
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      expect(halo.phase, HaloPhase.awaitingReboot);
      expect(halo.retrying, isTrue);
      await showPairing(tester, halo: halo, settings: await onboardedSettings(), light: light);

      expect(find.text('RECOVERY · STEP 2 OF 3'), findsOneWidget);
      expect(find.text('Watching for it'), findsOneWidget);
      expect(find.text('I restarted it and nothing happened'), findsOneWidget);
      await shootScreen(tester, light ? 'pairing_recover2_light' : 'pairing_recover2');

      await tester.pumpWidget(const SizedBox());
      halo.dispose();
    }
  });
}
