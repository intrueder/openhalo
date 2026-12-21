// HaloController pairing: a new device, a locked one and its recovery, cancelling, forgetting.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/halo/data/halo_link.dart';
import 'package:openhalo/halo/data/halo_store.dart';
import 'package:openhalo/halo/halo_connection.dart' show HaloPhase;
import 'package:openhalo/halo/halo_controller.dart';
import 'package:sh2_core/simulator.dart';

import 'support/fakes.dart';
import 'support/waiting.dart';

/// Secure storage that cannot decrypt what it holds, as after a restore onto another phone.
class BrokenStore extends TransientHaloStore {
  @override
  Future<SavedHalo?> load() async => throw StateError('could not decrypt');
}

void main() {
  late MockDevice device;
  late TransientHaloStore store;
  late HaloController controller;

  HaloController create() =>
      HaloController(store: store, connector: (id) async => MockLink(device));

  setUp(() {
    store = TransientHaloStore();
  });

  test('pairs an un-paired device and stores the password before sending it', () async {
    device = MockDevice();
    controller = create();
    await controller.load();
    expect(controller.phase, HaloPhase.unpaired);
    await controller.connect(id: 'AA:BB', name: 'My Halo');
    expect(controller.phase, HaloPhase.ready);
    expect(store.halo!.id, 'AA:BB');
    expect(store.halo!.name, 'My Halo');
    expect(String.fromCharCodes(device.flashPassword), store.halo!.password);
    expect(controller.state!.batteryPercent, 87);
    expect(controller.firmware, '2.2.5.0');
    controller.dispose();
  });

  test('cancelling a connection that hangs frees the controller for the next one', () async {
    device = MockDevice();
    final hanging = Completer<HaloLink>();
    var calls = 0;
    controller = HaloController(
      store: store,
      connector: (id) => calls++ == 0 ? hanging.future : Future.value(MockLink(device)),
    );
    await controller.load();
    unawaited(controller.connect(id: 'AA:BB', name: 'Far away'));
    await Future<void>.delayed(Duration.zero);
    expect(controller.phase, HaloPhase.connecting);
    await controller.cancelPairing();
    expect(controller.phase, HaloPhase.unpaired);

    await controller.connect(id: 'CC:DD', name: 'Close');
    expect(controller.phase, HaloPhase.ready);
    // The first connection arriving late must not disturb the second.
    hanging.complete(MockLink(MockDevice()));
    await Future<void>.delayed(Duration.zero);
    expect(controller.phase, HaloPhase.ready);
    expect(store.halo!.id, 'CC:DD');
    controller.dispose();
  });

  test('a store that cannot be read leaves the app unpaired, not stuck', () async {
    device = MockDevice(password: 'p' * 32);
    controller = HaloController(store: BrokenStore(), connector: (id) async => MockLink(device));
    await controller.load();
    expect(controller.phase, HaloPhase.unpaired);
    controller.dispose();
  });

  test('a device locked by the official app goes through reset, reboot and pairing', () async {
    device = MockDevice(password: 'set-by-the-official-app-long-ago');
    controller = create();
    await controller.load();
    await controller.connect(id: 'AA:BB', name: 'Halo');
    expect(controller.phase, HaloPhase.locked);
    expect(store.halo, isNull);

    await controller.resetLockedDevice();
    expect(controller.phase, HaloPhase.awaitingReboot);
    expect(store.halo!.awaitingReboot, isTrue);
    final password = store.halo!.password;

    // Finishing before the reboot does not work and does not lose the state.
    await controller.connect();
    expect(controller.phase, HaloPhase.awaitingReboot);

    await device.reboot();
    await controller.connect();
    expect(controller.phase, HaloPhase.ready);
    expect(store.halo!.awaitingReboot, isFalse);
    expect(store.halo!.password, password);
    expect(String.fromCharCodes(device.flashPassword), password);
    controller.dispose();
  });

  test('the awaiting-reboot state survives an app restart', () async {
    store.halo = SavedHalo(id: 'AA:BB', name: 'Halo', password: 'p' * 32, awaitingReboot: true);
    controller = create();
    await controller.load();
    expect(controller.phase, HaloPhase.awaitingReboot);
    controller.dispose();
  });

  test('cancelling while a reset is under way keeps the cancel and stores nothing', () async {
    device = MockDevice(password: 'set-by-the-official-app-long-ago');
    final hanging = Completer<HaloLink>();
    var calls = 0;
    controller = HaloController(
      store: store,
      connector: (id) => calls++ == 0 ? Future.value(MockLink(device)) : hanging.future,
    );
    await controller.load();
    await controller.connect(id: 'AA:BB', name: 'Halo');
    expect(controller.phase, HaloPhase.locked);

    unawaited(controller.resetLockedDevice());
    await pumpEventQueue();
    expect(controller.phase, HaloPhase.connecting);
    await controller.cancelPairing();
    expect(controller.phase, HaloPhase.unpaired);

    // The reset's connection arrives after the user left: it must change nothing.
    hanging.complete(MockLink(device));
    await pumpEventQueue();
    expect(controller.phase, HaloPhase.unpaired);
    expect(store.halo, isNull);
    expect(device.flashPassword, isNotEmpty, reason: 'the password was not reset');
    controller.dispose();
  });

  test('forget with unpair clears the password on the device', () async {
    device = MockDevice();
    controller = create();
    await controller.load();
    await controller.connect(id: 'AA:BB');
    await controller.forget(unpair: true);
    expect(controller.phase, HaloPhase.unpaired);
    expect(store.halo, isNull);
    expect(device.flashPassword, isEmpty);
    controller.dispose();
  });

  test('notices the restart during recovery and finishes pairing', () async {
    device = MockDevice(password: 'set-by-the-official-app-long-ago');
    var links = 0;
    controller = HaloController(
      store: store,
      connector: (id) async {
        links++;
        return MockLink(device);
      },
      autoReconnect: true,
      rebootPoll: const Duration(milliseconds: 20),
    );
    await controller.load();
    await controller.connect(id: 'AA:BB', name: 'Halo');
    await controller.resetLockedDevice();
    // Three automatic attempts have ended once the fourth starts.
    final polled = links;
    await until(() => links >= polled + 4);
    expect(links, greaterThanOrEqualTo(polled + 4));
    expect(
      controller.phase,
      HaloPhase.awaitingReboot,
      reason: 'the old password still works until the restart',
    );
    await device.reboot();
    // Ready comes before the attempt has set the device up; it ends when it no longer retries.
    await until(() => controller.phase == HaloPhase.ready && !controller.retrying);
    expect(controller.phase, HaloPhase.ready);
    expect(controller.justRecovered, isTrue);
    controller.dispose();
  });

  test('a typed password pairs a device another app set up', () async {
    device = MockDevice(password: 'from-another-phone');
    controller = create();
    await controller.load();
    await controller.connect(id: 'AA:BB');
    expect(controller.phase, HaloPhase.locked);
    await controller.connect(password: 'wrong');
    expect(controller.phase, HaloPhase.locked);
    expect(controller.error, isNotNull);
    await controller.connect(password: 'from-another-phone');
    expect(controller.phase, HaloPhase.ready);
    expect(store.halo!.password, 'from-another-phone');
    controller.dispose();
  });
}
