// The decisions of the pairing flow, without widgets: which step it shows, and what each answer does.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/halo_controller.dart';
import 'package:openhalo/halo_link.dart';
import 'package:openhalo/halo_scan.dart';
import 'package:openhalo/halo_store.dart';
import 'package:openhalo/permissions.dart';
import 'package:openhalo/screens/pairing/pairing_step.dart';
import 'package:openhalo/screens/pairing/pairing_view_model.dart';
import 'package:openhalo/settings.dart';
import 'package:sh2_core/sh2_core.dart';
import 'package:sh2_core/simulator.dart';

import 'support/harness.dart';

const _near = FoundHalo(id: 'D4:36:39:AA:A4:1F', name: 'SmartHalo 2', rssi: -48);
const _far = FoundHalo(id: 'D4:36:39:AA:09:C2', name: 'SmartHalo 2', rssi: -80);
const _nearLabel = 'SmartHalo 2 · A4:1F';
const _lockedPassword = 'set-by-the-official-app-long-ago';
final _noticedAt = DateTime(2026, 5, 3, 7, 52);

/// Settings of someone who has seen Welcome and the permissions before.
Future<AppSettings> _onboarded() async {
  final settings = AppSettings(MemoryStore());
  await settings.setBool('onboarded', true);
  return settings;
}

/// A view model over the collaborators of [h], with short pauses.
PairingViewModel _model(
  Harness h, {
  HaloController? halo,
  Duration quietPause = const Duration(seconds: 12),
  Duration noticePause = const Duration(seconds: 3),
}) {
  final model = PairingViewModel(
    halo: halo ?? h.halo,
    scanner: h.scanner,
    permissions: h.permissions,
    settings: h.settings,
    clock: () => _noticedAt,
    quietPause: quietPause,
    noticePause: noticePause,
  );
  addTearDown(model.dispose);
  return model;
}

/// Lets the microtasks and short waits of the simulated device run.
Future<void> _idle([int ms = 20]) => Future<void>.delayed(Duration(milliseconds: ms));

/// Waits, for at most five seconds, until [done] holds.
Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await _idle(50);
  }
  await _idle(60);
}

/// Every step the model showed, in order, without repeats.
List<PairingStep> _record(PairingViewModel model) {
  final seen = <PairingStep>[model.step];
  model.addListener(() {
    final step = model.step;
    if (step.id != seen.last.id) seen.add(step);
  });
  return seen;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('first launch: welcome, one permission per step, search, pairing', () async {
    final h = Harness(scanner: FakeHaloScanner(results: const [_near, _far]));
    addTearDown(h.dispose);
    h.permissions.granted.clear();
    final model = _model(h);
    await _idle();
    expect(model.step, isA<PairingWelcome>());
    expect(model.handlesBack, isFalse);

    await model.findHalo();
    expect(h.settings.onboarded, isTrue);
    expect(
      model.step,
      isA<PairingPermission>()
          .having((s) => s.permission, 'permission', AppPermission.bluetooth)
          .having((s) => s.index, 'index', 0)
          .having((s) => s.count, 'count', 3),
    );
    expect(model.handlesBack, isTrue);

    await model.allowPermission();
    expect(h.permissions.granted, contains(AppPermission.bluetooth));
    expect(
      model.step,
      isA<PairingPermission>()
          .having((s) => s.permission, 'permission', AppPermission.location)
          .having((s) => s.index, 'index', 1),
    );

    await model.skipPermission();
    expect(h.permissions.granted, isNot(contains(AppPermission.location)));
    expect(
      model.step,
      isA<PairingPermission>().having((s) => s.permission, 'p', AppPermission.notifications),
    );

    await model.allowPermission();
    await _idle();
    expect(h.permissions.granted, contains(AppPermission.notifications));
    expect(model.step, isA<PairingFound>().having((s) => s.devices, 'devices', [_near, _far]));

    final seen = _record(model);
    await model.pick(_near);
    await _until(() => h.halo.phase == HaloPhase.ready);
    expect(h.halo.justPaired, isTrue);
    expect(h.store.halo!.id, _near.id);
    expect(h.scanner.scanning, isFalse);
    expect(
      seen.whereType<PairingConnecting>().first,
      isA<PairingConnecting>()
          .having((s) => s.task, 'task', PairingTask.pairing)
          .having((s) => s.name, 'name', _nearLabel),
    );
    expect(model.step, isA<PairingPaired>());

    model.acknowledgePaired();
    await _idle();
    expect(h.halo.justPaired, isFalse);
    expect(model.step, isA<PairingDone>());
  });

  test('permissions already granted are not asked for again', () async {
    final h = Harness(scanner: FakeHaloScanner(results: const [_near]));
    addTearDown(h.dispose);
    h.permissions.granted.remove(AppPermission.location);
    final model = _model(h);
    await _idle();

    await model.findHalo();
    expect(
      model.step,
      isA<PairingPermission>()
          .having((s) => s.permission, 'permission', AppPermission.location)
          .having((s) => s.count, 'count', 1),
    );

    await model.allowPermission();
    await _idle();
    expect(model.step, isA<PairingFound>().having((s) => s.devices, 'devices', [_near]));
  });

  test('a second answer while the system dialog is open does not skip a step', () async {
    final h = Harness();
    addTearDown(h.dispose);
    h.permissions.granted.clear();
    final model = _model(h);
    await _idle();
    await model.findHalo();

    await Future.wait([model.allowPermission(), model.allowPermission()]);
    expect(model.step, isA<PairingPermission>().having((s) => s.index, 'index', 1));
  });

  test('without the Bluetooth permission the search offers it again', () async {
    final h = Harness(
      settings: await _onboarded(),
      scanner: FakeHaloScanner(results: const [_near]),
    );
    addTearDown(h.dispose);
    h.permissions.granted.remove(AppPermission.bluetooth);
    h.permissions.allow = false;
    final model = _model(h);
    await _idle();
    expect(
      model.step,
      isA<PairingBluetoothPermission>().having((s) => s.refused, 'refused', false),
    );
    expect(h.scanner.scanning, isFalse);

    // Android refuses without asking: the way on is the system settings.
    await model.allowBluetooth();
    expect(model.step, isA<PairingBluetoothPermission>().having((s) => s.refused, 'refused', true));

    h.permissions.granted.add(AppPermission.bluetooth);
    model.appResumed();
    await _idle();
    expect(model.step, isA<PairingFound>());
  });

  test('Bluetooth off: turning it on starts the search', () async {
    final scanner = FakeHaloScanner(results: const [_near], bluetooth: BluetoothAvailability.off);
    final h = Harness(settings: await _onboarded(), scanner: scanner);
    addTearDown(h.dispose);
    final model = _model(h);
    await _idle();
    expect(model.step, isA<PairingBluetoothOff>().having((s) => s.unsupported, 'none', false));

    await model.turnOnBluetooth();
    await _idle();
    expect(scanner.bluetooth, BluetoothAvailability.on);
    expect(model.step, isA<PairingFound>());
  });

  test('a phone without Bluetooth says so', () async {
    final scanner = FakeHaloScanner(bluetooth: BluetoothAvailability.unsupported);
    final h = Harness(settings: await _onboarded(), scanner: scanner);
    addTearDown(h.dispose);
    final model = _model(h);
    await _idle();
    expect(model.step, isA<PairingBluetoothOff>().having((s) => s.unsupported, 'none', true));
  });

  test('searching, the explanation while it goes on, nothing found, a quiet retry', () async {
    final scanner = FakeHaloScanner()..hold = true;
    final h = Harness(settings: await _onboarded(), scanner: scanner);
    addTearDown(h.dispose);
    final model = _model(h, quietPause: const Duration(milliseconds: 100));
    await _idle();
    expect(scanner.scanning, isTrue);
    expect(model.step, isA<PairingSearching>());

    model.showHelp();
    expect(model.step, isA<PairingNotFound>().having((s) => s.searching, 'searching', true));

    // The search ends with nothing: the explanation stays, and it searches again by itself.
    await scanner.stop();
    expect(model.step, isA<PairingNotFound>().having((s) => s.searching, 'searching', false));
    await _idle(200);
    expect(scanner.scanning, isTrue);
    expect(model.step, isA<PairingNotFound>().having((s) => s.searching, 'searching', true));

    scanner
      ..hold = false
      ..results = const [_near];
    model.searchAgain();
    await _idle();
    expect(model.step, isA<PairingFound>().having((s) => s.searching, 'searching', false));
  });

  test('an empty search shows the reasons, and searches again by itself', () async {
    final scanner = FakeHaloScanner();
    final h = Harness(settings: await _onboarded(), scanner: scanner);
    addTearDown(h.dispose);
    final model = _model(h, quietPause: const Duration(milliseconds: 100));
    await _idle();
    // A finished search that found nothing shows the reasons at once.
    expect(model.step, isA<PairingNotFound>().having((s) => s.searching, 'searching', false));

    scanner.results = const [_near];
    await _idle(200);
    expect(model.step, isA<PairingFound>());
  });

  test('dispose cancels the quiet search', () async {
    final scanner = FakeHaloScanner();
    final h = Harness(settings: await _onboarded(), scanner: scanner);
    addTearDown(h.dispose);
    final model = PairingViewModel(
      halo: h.halo,
      scanner: scanner,
      permissions: h.permissions,
      settings: h.settings,
      quietPause: const Duration(milliseconds: 100),
    );
    await _idle();
    scanner.hold = true;
    model.dispose();
    await _idle(200);
    expect(scanner.scanning, isFalse);
  });

  test('connecting shows the device, and cancel returns to the search', () async {
    final never = Completer<HaloLink>();
    final halo = HaloController(store: TransientHaloStore(), connector: (id) => never.future);
    addTearDown(halo.dispose);
    final h = Harness(
      settings: await _onboarded(),
      scanner: FakeHaloScanner(results: const [_near]),
    );
    addTearDown(h.dispose);
    final model = _model(h, halo: halo);
    await _idle();

    unawaited(model.pick(_near));
    await _idle();
    expect(halo.phase, HaloPhase.connecting);
    expect(
      model.step,
      isA<PairingConnecting>()
          .having((s) => s.task, 'task', PairingTask.pairing)
          .having((s) => s.name, 'name', _nearLabel)
          .having((s) => s.canCancel, 'canCancel', true),
    );
    expect(model.handlesBack, isTrue);

    await model.cancelConnecting();
    await _idle();
    expect(halo.phase, HaloPhase.unpaired);
    // Stopping half-way makes the connection fail; that failure is not shown.
    expect(halo.error, isNull);
    expect(model.alert, isNull);
    expect(model.step, isA<PairingFound>());
  });

  test('a locked device: confirm, erase, restart, finish by hand', () async {
    final h = Harness(
      devicePassword: _lockedPassword,
      settings: await _onboarded(),
      scanner: FakeHaloScanner(results: const [_near]),
    );
    addTearDown(h.dispose);
    final model = _model(h, noticePause: const Duration(hours: 1));
    await _idle();

    await model.pick(_near);
    await _until(() => h.halo.phase == HaloPhase.locked);
    expect(model.step, isA<PairingLocked>());
    expect(model.handlesBack, isFalse);

    final seen = _record(model);
    await model.erase();
    await _until(() => h.halo.phase == HaloPhase.awaitingReboot);
    expect(h.store.halo!.awaitingReboot, isTrue);
    expect(
      seen.whereType<PairingConnecting>().map((s) => s.task),
      everyElement(PairingTask.erasing),
    );
    // This controller does not look for the device by itself, and the step does not claim so.
    expect(model.step, isA<PairingAwaitingRestart>().having((s) => s.watching, 'watching', false));

    model.reportStuck();
    expect(
      model.step,
      isA<PairingFinishByHand>()
          .having((s) => s.name, 'name', 'SmartHalo 2')
          .having((s) => s.notYet, 'notYet', false),
    );
    expect(model.handlesBack, isTrue);
    model.back();
    expect(model.step, isA<PairingAwaitingRestart>());
    model.reportStuck();

    // Before the restart the device still holds its old password.
    await model.finishByHand();
    await _idle();
    expect(h.halo.phase, HaloPhase.awaitingReboot);
    expect(model.step, isA<PairingFinishByHand>().having((s) => s.notYet, 'notYet', true));

    await h.device.reboot();
    await model.finishByHand();
    await _until(() => h.halo.phase == HaloPhase.ready);
    expect(h.halo.justRecovered, isTrue);
    expect(model.step, isA<PairingRestartNoticed>().having((s) => s.at, 'at', _noticedAt));

    model.continueAfterNotice();
    expect(model.step, isA<PairingPaired>());

    model.acknowledgePaired();
    await _idle();
    expect(h.halo.justPaired, isFalse);
    expect(h.store.halo!.awaitingReboot, isFalse);
    expect(model.step, isA<PairingDone>());
  });

  test('the restart notice gives way to the celebration by itself', () async {
    final h = Harness(
      devicePassword: _lockedPassword,
      settings: await _onboarded(),
      scanner: FakeHaloScanner(results: const [_near]),
    );
    addTearDown(h.dispose);
    final model = _model(h, noticePause: const Duration(milliseconds: 100));
    await _idle();
    await model.pick(_near);
    await _until(() => h.halo.phase == HaloPhase.locked);
    await model.erase();
    await _until(() => h.halo.phase == HaloPhase.awaitingReboot);
    await h.device.reboot();
    await model.finishByHand();
    await _until(() => h.halo.phase == HaloPhase.ready);
    expect(model.step, isA<PairingRestartNoticed>());

    await _idle(200);
    expect(model.step, isA<PairingPaired>());
  });

  test('a locked device can be left alone', () async {
    final h = Harness(
      devicePassword: _lockedPassword,
      settings: await _onboarded(),
      scanner: FakeHaloScanner(results: const [_near]),
    );
    addTearDown(h.dispose);
    final model = _model(h);
    await _idle();
    await model.pick(_near);
    await _until(() => h.halo.phase == HaloPhase.locked);

    await model.leaveLocked();
    await _until(() => h.halo.phase == HaloPhase.unpaired);
    expect(h.store.halo, isNull);
    expect(model.step, isA<PairingFound>());
  });

  test('the recovery can be stopped after the erase', () async {
    final h = Harness(
      devicePassword: _lockedPassword,
      settings: await _onboarded(),
      scanner: FakeHaloScanner(results: const [_near]),
    );
    addTearDown(h.dispose);
    final model = _model(h);
    await _idle();
    await model.pick(_near);
    await _until(() => h.halo.phase == HaloPhase.locked);
    await model.erase();
    await _until(() => h.halo.phase == HaloPhase.awaitingReboot);
    model.reportStuck();

    await model.stopRecovery();
    await _until(() => h.halo.phase == HaloPhase.unpaired);
    expect(model.step, isA<PairingFound>());
  });

  test('a locked device pairs with a typed password', () async {
    final h = Harness(
      devicePassword: 'A7F29C',
      settings: await _onboarded(),
      scanner: FakeHaloScanner(results: const [_near]),
    );
    addTearDown(h.dispose);
    final model = _model(h);
    await _idle();
    await model.pick(_near);
    await _until(() => h.halo.phase == HaloPhase.locked);

    model.enterPassword();
    expect(model.step, isA<PairingPassword>());
    expect(model.handlesBack, isTrue);
    model.back();
    expect(model.step, isA<PairingLocked>());
    model.enterPassword();

    await model.submitPassword('wrong');
    await _until(() => h.halo.error != null);
    expect(h.halo.phase, HaloPhase.locked);
    expect(model.step, isA<PairingPassword>());
    expect(model.alert, 'The device did not accept that password.');

    model.dismissAlert();
    expect(h.halo.error, isNull);
    expect(model.alert, isNull);

    await model.submitPassword('A7F29C');
    await _until(() => h.halo.phase == HaloPhase.ready);
    expect(h.store.halo!.password, 'A7F29C');
    expect(model.step, isA<PairingPaired>());
  });

  test('recovery with a controller that watches for the restart', () async {
    final device = MockDevice(password: _lockedPassword);
    final store = TransientHaloStore()
      ..halo = SavedHalo(
        id: _near.id,
        name: 'SmartHalo 2',
        password: 'p' * 32,
        awaitingReboot: true,
      );
    final halo = HaloController(
      store: store,
      connector: (id) async => MockLink(device),
      autoReconnect: true,
      rebootPoll: const Duration(hours: 1),
    );
    addTearDown(halo.dispose);
    await halo.load();
    await _idle(300);
    final h = Harness(settings: await _onboarded());
    addTearDown(h.dispose);
    final model = _model(h, halo: halo);
    await _idle();

    expect(halo.retrying, isTrue);
    expect(model.step, isA<PairingAwaitingRestart>().having((s) => s.watching, 'watching', true));
  });

  test('out of range: retry, the failure, forgetting', () async {
    final store = TransientHaloStore()
      ..halo = SavedHalo(id: _near.id, name: 'Commuter', password: 'p' * 32);
    final halo = HaloController(
      store: store,
      connector: (id) async => throw Sh2LinkException('out of range'),
    );
    addTearDown(halo.dispose);
    await halo.load();
    final h = Harness();
    addTearDown(h.dispose);
    final model = _model(h, halo: halo);
    await _idle();

    expect(
      model.step,
      isA<PairingOutOfRange>()
          .having((s) => s.name, 'name', 'Commuter')
          .having((s) => s.battery, 'battery', isNull)
          .having((s) => s.retrying, 'retrying', false)
          .having((s) => s.automatic, 'automatic', false)
          .having((s) => s.alarmArmed, 'alarmArmed', false),
    );
    expect(model.savedName, 'Commuter');

    await model.retryConnection();
    await _idle();
    expect(halo.phase, HaloPhase.disconnected);
    expect(model.alert, 'out of range');

    model.dismissAlert();
    expect(halo.error, isNull);
    expect(model.alert, isNull);

    await model.forget();
    await _idle();
    expect(halo.phase, HaloPhase.unpaired);
    expect(store.halo, isNull);
    expect(model.step, isA<PairingWelcome>());
  });

  test('out of range with automatic attempts says so', () async {
    final store = TransientHaloStore()
      ..halo = SavedHalo(id: _near.id, name: 'Commuter', password: 'p' * 32);
    final halo = HaloController(
      store: store,
      connector: (id) async => throw Sh2LinkException('out of range'),
      autoReconnect: true,
      retryDelays: const [Duration.zero, Duration.zero, Duration.zero, Duration(hours: 1)],
    );
    addTearDown(halo.dispose);
    await halo.load();
    await _idle(100);
    final h = Harness();
    addTearDown(h.dispose);
    final model = _model(h, halo: halo);
    await _idle();

    expect(halo.error, isNull, reason: 'a failed automatic attempt shows no alert');
    expect(model.alert, isNull);
    expect(
      model.step,
      isA<PairingOutOfRange>()
          .having((s) => s.retrying, 'retrying', true)
          .having((s) => s.automatic, 'automatic', true),
    );
  });

  test('the demo mode starts from Welcome', () async {
    final h = Harness();
    addTearDown(h.dispose);
    final model = _model(h);
    await _idle();
    final seen = _record(model);

    await model.startDemo();
    await _until(() => h.halo.demo && !h.halo.justPaired);
    expect(h.halo.demo, isTrue);
    expect(h.halo.phase, HaloPhase.ready);
    expect(seen[1], isA<PairingConnecting>().having((s) => s.task, 'task', PairingTask.demo));
    expect(seen.whereType<PairingPaired>(), isEmpty);
    expect(model.step, isA<PairingDone>());
  });

  test('Back from the search returns to Welcome, and the search can start again', () async {
    final scanner = FakeHaloScanner()..hold = true;
    final h = Harness(settings: await _onboarded(), scanner: scanner);
    addTearDown(h.dispose);
    final model = _model(h);
    await _idle();
    expect(model.step, isA<PairingSearching>());
    expect(model.handlesBack, isTrue);

    model.back();
    await _idle();
    expect(model.step, isA<PairingWelcome>());
    expect(model.handlesBack, isFalse);
    expect(scanner.scanning, isFalse);

    await model.findHalo();
    await _idle();
    expect(model.step, isA<PairingSearching>());
  });
}
