// First launch, pairing, recovery and the connection errors, driven against the simulated device.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/app_scope.dart';
import 'package:openhalo/halo_controller.dart';
import 'package:openhalo/halo_link.dart';
import 'package:openhalo/halo_scan.dart';
import 'package:openhalo/halo_store.dart';
import 'package:openhalo/permissions.dart';
import 'package:openhalo/screens/pairing/pairing_flow.dart';
import 'package:openhalo/settings.dart';
import 'package:openhalo/ui/halo.dart';
import 'package:openhalo/ui/tokens.dart';
import 'package:openhalo/ui/widgets.dart';
import 'package:sh2_core/sh2_core.dart';
import 'package:sh2_core/simulator.dart';

import 'support/goldens.dart';
import 'support/harness.dart';

const _near = FoundHalo(id: 'D4:36:39:AA:A4:1F', name: 'SmartHalo 2', rssi: -48);
const _far = FoundHalo(id: 'D4:36:39:AA:09:C2', name: 'SmartHalo 2', rssi: -80);
const _nearLabel = 'SmartHalo 2 · A4:1F';
const _lockedPassword = 'set-by-the-official-app-long-ago';

/// Settings of someone who has seen Welcome and the permissions before.
Future<AppSettings> _onboarded() async {
  final settings = AppSettings(MemoryStore());
  await settings.setBool('onboarded', true);
  return settings;
}

Future<void> _settle(WidgetTester tester, [Duration time = const Duration(seconds: 1)]) async {
  for (var elapsed = Duration.zero; elapsed < time; elapsed += const Duration(milliseconds: 50)) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _shoot(WidgetTester tester, String name) => shootScreen(tester, name);

/// Shows the flow on a controller the test built itself, on a 412 by 915 phone.
Future<void> _show(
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
  await _settle(tester);
}

/// Taps something whose action talks to the simulated device, which needs real time.
/// Waits, for at most five seconds, until [done] says the work has finished.
Future<void> _tapLive(WidgetTester tester, Finder finder, {bool Function()? done}) async {
  await tester.runAsync(() async {
    await tester.tap(finder);
    for (var i = 0; i < 100 && !(done?.call() ?? true); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await Future<void>.delayed(const Duration(milliseconds: 60));
  });
  await _settle(tester);
}

Finder get _dismiss =>
    find.byWidgetPredicate((widget) => widget is OhIconButton && widget.label == 'Dismiss');

void main() {
  setUpAll(loadAppFonts);
  setUp(() => PairingFlow.now = () => DateTime(2026, 5, 3, 7, 52));
  tearDown(() => PairingFlow.now = DateTime.now);

  testWidgets('first launch: welcome, one permission per step, search, pairing', (tester) async {
    final h = Harness(scanner: FakeHaloScanner(results: const [_near, _far]));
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
    expect(find.text(_nearLabel), findsOneWidget);
    expect(find.text('Very close · strong signal'), findsOneWidget);
    expect(find.text('A few metres away · weaker signal'), findsOneWidget);
    expect(find.byType(SignalBars), findsNWidgets(2));
    await h.shoot(tester, 'pairing_found');

    await _tapLive(tester, find.text(_nearLabel), done: () => h.halo.phase == HaloPhase.ready);
    expect(h.halo.phase, HaloPhase.ready);
    expect(h.halo.justPaired, isTrue);
    expect(h.store.halo!.id, _near.id);
    expect(h.scanner.scanning, isFalse);
    expect(find.text('Welcome back.'), findsOneWidget);
    await h.shoot(tester, 'pairing_paired');

    await tester.tap(find.text('Take a look'));
    await h.settle(tester);
    expect(h.halo.justPaired, isFalse);
  });

  testWidgets('permissions already granted are not asked for again', (tester) async {
    final h = Harness(scanner: FakeHaloScanner(results: const [_near]));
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
      settings: await _onboarded(),
      scanner: FakeHaloScanner(results: const [_near]),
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
    final scanner = FakeHaloScanner(results: const [_near], bluetooth: BluetoothAvailability.off);
    final h = Harness(settings: await _onboarded(), scanner: scanner);
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow());

    expect(find.text('Bluetooth is off'), findsOneWidget);
    await h.shoot(tester, 'pairing_bt_off');

    await tester.tap(find.text('Turn on Bluetooth'));
    await h.settle(tester);
    expect(scanner.bluetooth, BluetoothAvailability.on);
    expect(find.text('There you are'), findsOneWidget);
  });

  testWidgets('searching, the explanation while it goes on, and nothing found', (tester) async {
    final scanner = FakeHaloScanner()..hold = true;
    final h = Harness(settings: await _onboarded(), scanner: scanner);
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
      ..results = const [_near];
    await tester.tap(find.text('Search again'));
    await h.settle(tester);
    expect(find.text('One device is in range.'), findsOneWidget);
  });

  testWidgets('connecting shows the device, and cancel returns to the search', (tester) async {
    final never = Completer<HaloLink>();
    final halo = HaloController(store: TransientHaloStore(), connector: (id) => never.future);
    addTearDown(halo.dispose);
    await _show(
      tester,
      halo: halo,
      settings: await _onboarded(),
      scanner: FakeHaloScanner(results: const [_near]),
    );

    await tester.tap(find.text(_nearLabel));
    await _settle(tester);
    expect(halo.phase, HaloPhase.connecting);
    expect(find.text('Saying hello'), findsOneWidget);
    expect(find.textContaining('Connecting to $_nearLabel.'), findsOneWidget);
    await _shoot(tester, 'pairing_connecting');

    await tester.tap(find.text('Cancel'));
    await _settle(tester);
    expect(halo.phase, HaloPhase.unpaired);
    expect(find.text('There you are'), findsOneWidget);
  });

  testWidgets('a locked device: confirm, erase, restart, finish by hand', (tester) async {
    final h = Harness(
      devicePassword: _lockedPassword,
      settings: await _onboarded(),
      scanner: FakeHaloScanner(results: const [_near]),
    );
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow());

    await _tapLive(tester, find.text(_nearLabel), done: () => h.halo.phase == HaloPhase.locked);
    expect(h.halo.phase, HaloPhase.locked);
    expect(find.text('RECOVERY · STEP 1 OF 3'), findsOneWidget);
    expect(find.text('Connected, but still locked to the old app'), findsOneWidget);

    // Nothing is erased before the user said the device is theirs.
    final erase = find.text('Erase the old pairing').last;
    await _tapLive(tester, erase);
    expect(h.halo.phase, HaloPhase.locked);

    await tester.tap(find.text('This is my own SmartHalo'));
    await h.settle(tester);
    await h.shoot(tester, 'pairing_recover1');

    await _tapLive(tester, erase, done: () => h.halo.phase == HaloPhase.awaitingReboot);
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
    await _tapLive(
      tester,
      find.text('Finish pairing'),
      done: () => tried && h.halo.phase == HaloPhase.awaitingReboot,
    );
    h.halo.removeListener(watch);
    expect(h.halo.phase, HaloPhase.awaitingReboot);
    expect(find.text('Still locked'), findsOneWidget);

    await h.run(tester, h.device.reboot);
    await _tapLive(
      tester,
      find.text('Finish pairing'),
      done: () => h.halo.phase == HaloPhase.ready,
    );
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
      devicePassword: _lockedPassword,
      settings: await _onboarded(),
      scanner: FakeHaloScanner(results: const [_near]),
    );
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow());
    await _tapLive(tester, find.text(_nearLabel), done: () => h.halo.phase == HaloPhase.locked);
    expect(h.halo.phase, HaloPhase.locked);

    await _tapLive(tester, find.text('Not now'), done: () => h.halo.phase == HaloPhase.unpaired);
    expect(h.halo.phase, HaloPhase.unpaired);
    expect(h.store.halo, isNull);
    expect(find.text('There you are'), findsOneWidget);
  });

  testWidgets('a locked device pairs with a typed password', (tester) async {
    final h = Harness(
      devicePassword: 'A7F29C',
      settings: await _onboarded(),
      scanner: FakeHaloScanner(results: const [_near]),
    );
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow());
    await _tapLive(tester, find.text(_nearLabel), done: () => h.halo.phase == HaloPhase.locked);

    await tester.tap(find.text('I have the password'));
    await h.settle(tester);
    expect(find.text('Coming from another phone?'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.pump();
    await _tapLive(tester, find.text('Pair with this password'), done: () => h.halo.error != null);
    expect(h.halo.phase, HaloPhase.locked);
    expect(find.text('The device did not accept that password.'), findsOneWidget);

    await tester.tap(_dismiss);
    await h.settle(tester);
    expect(h.halo.error, isNull);
    expect(find.text('The device did not accept that password.'), findsNothing);

    await tester.enterText(find.byType(TextField), 'A7F2 9C');
    await tester.pump();
    await h.shoot(tester, 'pairing_password_enter');

    await _tapLive(
      tester,
      find.text('Pair with this password'),
      done: () => h.halo.phase == HaloPhase.ready,
    );
    expect(h.halo.phase, HaloPhase.ready);
    expect(h.store.halo!.password, 'A7F29C');
    expect(find.text('Welcome back.'), findsOneWidget);
  });

  testWidgets('recovery with a controller that watches for the restart', (tester) async {
    final device = MockDevice(password: _lockedPassword);
    final store = TransientHaloStore()
      ..halo = SavedHalo(
        id: _near.id,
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
      await _show(tester, halo: halo, settings: await _onboarded(), light: light);

      expect(find.text('RECOVERY · STEP 2 OF 3'), findsOneWidget);
      expect(find.text('Watching for it'), findsOneWidget);
      expect(find.text('I restarted it and nothing happened'), findsOneWidget);
      await _shoot(tester, light ? 'pairing_recover2_light' : 'pairing_recover2');

      await tester.pumpWidget(const SizedBox());
      halo.dispose();
    }
  });

  testWidgets('out of range: retry, the failure, trying again by itself, forgetting', (
    tester,
  ) async {
    final store = TransientHaloStore()
      ..halo = SavedHalo(id: _near.id, name: 'Commuter', password: 'p' * 32);
    final halo = HaloController(
      store: store,
      connector: (id) async => throw Sh2LinkException('out of range'),
    );
    addTearDown(halo.dispose);
    await halo.load();
    await _show(tester, halo: halo);

    expect(halo.phase, HaloPhase.disconnected);
    expect(find.text('Commuter'), findsOneWidget);
    expect(find.text('Out of range'), findsOneWidget);
    expect(find.text('Your halo is out of reach'), findsOneWidget);
    expect(find.text('Trying again by itself'), findsNothing);
    await _shoot(tester, 'pairing_err_out_of_range');

    await tester.tap(find.text('Look for it now'));
    await _settle(tester);
    expect(halo.phase, HaloPhase.disconnected);
    expect(find.text('out of range'), findsOneWidget);
    await _shoot(tester, 'pairing_err_out_of_range_failed');

    await tester.tap(_dismiss);
    await _settle(tester);
    expect(halo.error, isNull);
    expect(find.text('out of range'), findsNothing);

    // Forgetting sits behind a confirmation.
    await tester.tap(find.text('Forget this halo'));
    await _settle(tester);
    expect(find.text('Forget Commuter?'), findsOneWidget);
    await tester.tap(find.text('Keep it'));
    await _settle(tester);
    expect(store.halo, isNotNull);

    await tester.tap(find.text('Forget this halo'));
    await _settle(tester);
    await tester.tap(find.text('Forget this halo').last);
    await _settle(tester);
    expect(halo.phase, HaloPhase.unpaired);
    expect(store.halo, isNull);
    expect(find.text('Find my halo'), findsOneWidget);
  });

  testWidgets('out of range with automatic attempts says so', (tester) async {
    final store = TransientHaloStore()
      ..halo = SavedHalo(id: _near.id, name: 'Commuter', password: 'p' * 32);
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
    await _show(tester, halo: halo);

    expect(halo.retrying, isTrue);
    expect(find.text('Trying again by itself'), findsOneWidget);
    expect(find.textContaining('It reconnects by itself'), findsOneWidget);
    await _shoot(tester, 'pairing_err_out_of_range_retrying');

    await tester.pumpWidget(const SizedBox());
    halo.dispose();
  });

  testWidgets('the demo mode starts from Welcome', (tester) async {
    final h = Harness();
    addTearDown(h.dispose);
    await h.show(tester, const PairingFlow());

    await _tapLive(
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
    final h = Harness(settings: await _onboarded(), scanner: scanner);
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
    final h = Harness(scanner: FakeHaloScanner(results: const [_near, _far]));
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
    await _show(tester, halo: halo, scanner: scanner, textScale: 2);
    expect(find.text('Find my halo'), findsOneWidget);

    await tester.ensureVisible(find.text('Find my halo'));
    await tester.pump();
    await tester.tap(find.text('Find my halo'));
    await _settle(tester);
    expect(find.text('Nothing nearby yet'), findsOneWidget);

    scanner.results = const [_near, _far];
    await tester.ensureVisible(find.text('Search again'));
    await tester.pump();
    await tester.tap(find.text('Search again'));
    await _settle(tester);
    expect(find.text('There you are'), findsOneWidget);
  });
}
