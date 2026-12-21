// The pairing view model from first launch to the search: Welcome, permissions, Bluetooth, the demo.

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/core/permissions.dart';
import 'package:openhalo/halo/data/halo_scan.dart';
import 'package:openhalo/halo/halo_connection.dart' show HaloPhase;
import 'package:openhalo/ui/features/pairing/view_models/pairing_step.dart';

import 'support/harness.dart';
import 'support/pairing_model_rig.dart';
import 'support/pairing_samples.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('first launch: welcome, one permission per step, search, pairing', () async {
    final h = Harness(scanner: FakeHaloScanner(results: const [nearHalo, farHalo]));
    addTearDown(h.dispose);
    h.permissions.granted.clear();
    final model = pairingModel(h);
    await idle();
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
    await idle();
    expect(h.permissions.granted, contains(AppPermission.notifications));
    expect(
      model.step,
      isA<PairingFound>().having((s) => s.devices, 'devices', [nearHalo, farHalo]),
    );

    final seen = recordSteps(model);
    await model.pick(nearHalo);
    await until(() => h.halo.phase == HaloPhase.ready);
    expect(h.halo.justPaired, isTrue);
    expect(h.store.halo!.id, nearHalo.id);
    expect(h.scanner.scanning, isFalse);
    expect(
      seen.whereType<PairingConnecting>().first,
      isA<PairingConnecting>()
          .having((s) => s.task, 'task', PairingTask.pairing)
          .having((s) => s.name, 'name', nearLabel),
    );
    expect(model.step, isA<PairingPaired>());

    model.acknowledgePaired();
    await idle();
    expect(h.halo.justPaired, isFalse);
    expect(model.step, isA<PairingDone>());
  });

  test('permissions already granted are not asked for again', () async {
    final h = Harness(scanner: FakeHaloScanner(results: const [nearHalo]));
    addTearDown(h.dispose);
    h.permissions.granted.remove(AppPermission.location);
    final model = pairingModel(h);
    await idle();

    await model.findHalo();
    expect(
      model.step,
      isA<PairingPermission>()
          .having((s) => s.permission, 'permission', AppPermission.location)
          .having((s) => s.count, 'count', 1),
    );

    await model.allowPermission();
    await idle();
    expect(model.step, isA<PairingFound>().having((s) => s.devices, 'devices', [nearHalo]));
  });

  test('a second answer while the system dialog is open does not skip a step', () async {
    final h = Harness();
    addTearDown(h.dispose);
    h.permissions.granted.clear();
    final model = pairingModel(h);
    await idle();
    await model.findHalo();

    await Future.wait([model.allowPermission(), model.allowPermission()]);
    expect(model.step, isA<PairingPermission>().having((s) => s.index, 'index', 1));
  });

  test('without the Bluetooth permission the search offers it again', () async {
    final h = Harness(
      settings: await onboardedSettings(),
      scanner: FakeHaloScanner(results: const [nearHalo]),
    );
    addTearDown(h.dispose);
    h.permissions.granted.remove(AppPermission.bluetooth);
    h.permissions.allow = false;
    final model = pairingModel(h);
    await idle();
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
    await idle();
    expect(model.step, isA<PairingFound>());
  });

  test('Bluetooth off: turning it on starts the search', () async {
    final scanner = FakeHaloScanner(
      results: const [nearHalo],
      bluetooth: BluetoothAvailability.off,
    );
    final h = Harness(settings: await onboardedSettings(), scanner: scanner);
    addTearDown(h.dispose);
    final model = pairingModel(h);
    await idle();
    expect(model.step, isA<PairingBluetoothOff>().having((s) => s.unsupported, 'none', false));

    await model.turnOnBluetooth();
    await idle();
    expect(scanner.bluetooth, BluetoothAvailability.on);
    expect(model.step, isA<PairingFound>());
  });

  test('a phone without Bluetooth says so', () async {
    final scanner = FakeHaloScanner(bluetooth: BluetoothAvailability.unsupported);
    final h = Harness(settings: await onboardedSettings(), scanner: scanner);
    addTearDown(h.dispose);
    final model = pairingModel(h);
    await idle();
    expect(model.step, isA<PairingBluetoothOff>().having((s) => s.unsupported, 'none', true));
  });

  test('the demo mode starts from Welcome', () async {
    final h = Harness();
    addTearDown(h.dispose);
    final model = pairingModel(h);
    await idle();
    final seen = recordSteps(model);

    await model.startDemo();
    await until(() => h.halo.demo && !h.halo.justPaired);
    expect(h.halo.demo, isTrue);
    expect(h.halo.phase, HaloPhase.ready);
    expect(seen[1], isA<PairingConnecting>().having((s) => s.task, 'task', PairingTask.demo));
    expect(seen.whereType<PairingPaired>(), isEmpty);
    expect(model.step, isA<PairingDone>());
  });

  test('Back from the search returns to Welcome, and the search can start again', () async {
    final scanner = FakeHaloScanner()..hold = true;
    final h = Harness(settings: await onboardedSettings(), scanner: scanner);
    addTearDown(h.dispose);
    final model = pairingModel(h);
    await idle();
    expect(model.step, isA<PairingSearching>());
    expect(model.handlesBack, isTrue);

    model.back();
    await idle();
    expect(model.step, isA<PairingWelcome>());
    expect(model.handlesBack, isFalse);
    expect(scanner.scanning, isFalse);

    await model.findHalo();
    await idle();
    expect(model.step, isA<PairingSearching>());
  });
}
