import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/halo_controller.dart';
import 'package:openhalo/halo_link.dart';
import 'package:openhalo/halo_store.dart';
import 'package:sh2_core/sh2_core.dart';
import 'package:sh2_core/simulator.dart';

import 'support/fakes.dart';

/// A link whose closing fails, as Bluetooth can when the device is already gone.
class StuckLink extends MockLink {
  StuckLink(super.device);
  @override
  Future<void> disconnect() async => throw StateError('disconnect failed');
}

/// A device whose Bluetooth writes fail while [failing] is set, as when the link breaks.
class FailingDevice extends MockDevice {
  bool failing = false;
  @override
  Future<void> write(String characteristic, Uint8List value) async {
    if (failing) throw StateError('write failed');
    return super.write(characteristic, value);
  }
}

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

  test('reconnects with the saved password after an app restart', () async {
    device = MockDevice(password: 'p' * 32);
    store.halo = SavedHalo(
      id: 'AA:BB',
      name: 'Halo',
      password: 'p' * 32,
      alarmArmed: true,
      tapCode: 'SLSLS',
    );
    controller = create();
    await controller.load();
    expect(controller.phase, HaloPhase.disconnected);
    await controller.connect();
    expect(controller.phase, HaloPhase.ready);
    expect(
      device.commands.any((c) => c.length == 10 && c[0] == 3 && c[1] == 3 && c[8] == 1),
      isTrue,
      reason: 'the alarm configuration is sent again on connection',
    );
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

  test('commands update the device and the saved settings', () async {
    device = MockDevice();
    controller = create();
    await controller.load();
    await controller.connect(id: 'AA:BB');
    await controller.setLight(true);
    expect(device.commands, contains(equals([1, 4, 1, 0])));
    await controller.setAlarm(armed: true, tapCode: 'SLLSL');
    expect(store.halo!.alarmArmed, isTrue);
    expect(store.halo!.tapCode, 'SLLSL');
    // Blinking: the first time lifts the lock with the short form, later changes use the long one.
    await controller.setLightSettings(mode: LightMode.blinking, brightness: 60);
    expect(device.commands.last, [1, 16, 1, 60, 0]);
    expect(store.halo!.blinkUnlocked, isTrue);
    await controller.setLightSettings(brightness: 40);
    expect(device.commands.last, [1, 16, 1, 40, 0, 0]);
    expect(controller.lightBrightness, 40);
    await controller.rename('Commuter');
    expect(store.halo!.name, 'Commuter');
    expect(controller.error, isNull);
    controller.dispose();
  });

  test('retryLast repeats the command that attempt ran last', () async {
    device = MockDevice();
    controller = create();
    await controller.retryLast();
    final runs = <String>[];
    await controller.attempt(() async => runs.add('light'));
    await controller.attempt(() async => runs.add('horn'));
    await controller.retryLast();
    await controller.retryLast();
    expect(runs, ['light', 'horn', 'horn', 'horn']);
    controller.dispose();
  });

  test('a lost connection is reported and the app goes back to disconnected', () async {
    device = MockDevice();
    controller = create();
    await controller.load();
    await controller.connect(id: 'AA:BB');
    await device.reboot();
    await pumpEventQueue();
    expect(controller.phase, HaloPhase.disconnected);
    expect(controller.error, isNotNull);
    controller.dispose();
  });

  test('a lost connection that fails to close still goes back to disconnected', () async {
    device = MockDevice();
    controller = HaloController(store: store, connector: (id) async => StuckLink(device));
    await controller.load();
    await controller.connect(id: 'AA:BB');
    await device.reboot();
    await pumpEventQueue();
    expect(controller.phase, HaloPhase.disconnected);
    expect(controller.log.map((e) => e.text), contains(contains('closing the link failed')));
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

  test('display commands that fail to write are logged, not thrown', () async {
    final failing = FailingDevice();
    controller = HaloController(store: store, connector: (id) async => MockLink(failing));
    await controller.load();
    await controller.connect(id: 'AA:BB');
    failing.failing = true;
    await controller.sendCommands([Sh2Commands.logo()]);
    expect(controller.log.map((e) => e.text), contains(contains('display commands failed')));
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

  test('a connection failure keeps the phase and shows the reason', () async {
    controller = HaloController(
      store: store,
      connector: (id) async => throw Sh2LinkException('out of range'),
    );
    await controller.load();
    await controller.connect(id: 'AA:BB');
    expect(controller.phase, HaloPhase.unpaired);
    expect(controller.error, 'out of range');
    controller.dispose();
  });

  test('at launch, the first failed attempts still show as connecting, with no banner', () async {
    device = MockDevice(password: 'p' * 32);
    store.halo = SavedHalo(id: 'AA:BB', name: 'Halo', password: 'p' * 32);
    var calls = 0;
    controller = HaloController(
      store: store,
      connector: (id) async {
        if (calls++ < 2) {
          throw HaloLinkException(
            HaloLinkException.unreachable,
            detail: 'android-code: 147 | GATT_CONNECTION_TIMEOUT',
          );
        }
        return MockLink(device);
      },
      autoReconnect: true,
      retryDelays: const [Duration(milliseconds: 5)],
    );
    final phases = <HaloPhase>[];
    final errors = <String?>[];
    controller.addListener(() {
      phases.add(controller.phase);
      errors.add(controller.error);
    });
    await controller.load();
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(controller.phase, HaloPhase.ready);
    expect(phases, isNot(contains(HaloPhase.disconnected)));
    expect(errors.whereType<String>(), isEmpty);
    expect(
      controller.log.map((e) => e.text),
      contains('connect failed: android-code: 147 | GATT_CONNECTION_TIMEOUT'),
    );
    controller.dispose();
  });

  test(
    'after the quiet attempts it is out of range; a retry the user asks for explains why',
    () async {
      store.halo = SavedHalo(id: 'AA:BB', name: 'Halo', password: 'p' * 32);
      controller = HaloController(
        store: store,
        connector: (id) async => throw HaloLinkException(
          HaloLinkException.unreachable,
          detail: 'android-code: 147 | GATT_CONNECTION_TIMEOUT',
        ),
        autoReconnect: true,
        retryDelays: const [
          Duration(milliseconds: 5),
          Duration(milliseconds: 5),
          Duration(milliseconds: 5),
          Duration(hours: 1),
        ],
      );
      await controller.load();
      expect(controller.phase, HaloPhase.connecting);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(controller.phase, HaloPhase.disconnected);
      expect(controller.error, isNull);
      await controller.connect();
      expect(controller.phase, HaloPhase.disconnected);
      expect(controller.error, HaloLinkException.unreachable);
      controller.dispose();
    },
  );

  test('Bluetooth errors are put in words; the code stays for the log', () {
    HaloLinkException from(ErrorPlatform platform, int code, String text) =>
        HaloLinkException.from(FlutterBluePlusException(platform, 'connect', code, text));
    final timeout = from(ErrorPlatform.android, 147, 'GATT_CONNECTION_TIMEOUT');
    expect(timeout.message, HaloLinkException.unreachable);
    expect(timeout.detail, contains('147'));
    expect(
      from(ErrorPlatform.android, 133, 'ANDROID_SPECIFIC_ERROR').message,
      HaloLinkException.unreachable,
    );
    expect(
      from(ErrorPlatform.fbp, FbpErrorCode.timeout.index, 'Timed out after 20s').message,
      HaloLinkException.unreachable,
    );
    expect(
      from(ErrorPlatform.android, 19, 'GATT_CONN_TERMINATE_PEER_USER').message,
      "Couldn't connect to your halo (Bluetooth error 19).",
    );
  });

  test('connects again by itself after the link drops', () async {
    device = MockDevice();
    controller = HaloController(
      store: store,
      connector: (id) async => MockLink(device),
      autoReconnect: true,
      retryDelays: const [Duration(milliseconds: 10)],
    );
    await controller.load();
    await controller.connect(id: 'AA:BB');
    await device.reboot();
    await pumpEventQueue();
    expect(controller.phase, HaloPhase.disconnected);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(controller.phase, HaloPhase.ready);
    await controller.disconnect();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(
      controller.phase,
      HaloPhase.disconnected,
      reason: 'a disconnect the user asked for stays',
    );
    controller.dispose();
  });

  test('notices the restart during recovery and finishes pairing', () async {
    device = MockDevice(password: 'set-by-the-official-app-long-ago');
    controller = HaloController(
      store: store,
      connector: (id) async => MockLink(device),
      autoReconnect: true,
      rebootPoll: const Duration(milliseconds: 20),
    );
    await controller.load();
    await controller.connect(id: 'AA:BB', name: 'Halo');
    await controller.resetLockedDevice();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(
      controller.phase,
      HaloPhase.awaitingReboot,
      reason: 'the old password still works until the restart',
    );
    await device.reboot();
    await Future<void>.delayed(const Duration(milliseconds: 200));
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

  test('taps run shortcuts, unless a screen is listening', () async {
    device = MockDevice()..lightOn = false;
    controller = create();
    await controller.load();
    await controller.connect(id: 'AA:BB');
    final taps = <String>[];
    controller.taps.listen((t) => taps.add(t.pattern));
    device.push([0, 0x01, 1]); // one long tap: the light, by default
    await pumpEventQueue();
    expect(device.commands, contains(equals([1, 4, 1, 0])));
    controller.captureTaps = true;
    final before = device.commands.length;
    device.push([0, 0x02, 2]); // short, long: the horn, by default
    await pumpEventQueue();
    expect(device.commands.length, before);
    expect(taps, ['l', 'sl']);
    await controller.setShortcut('l', HaloAction.none);
    expect(controller.shortcut('l'), HaloAction.none);
    controller.dispose();
  });

  test('the light follows the device, and the alarm recap is read on connection', () async {
    device = MockDevice(password: 'p' * 32)
      ..alarmTriggers = 3
      ..lightOn = false;
    store.halo = SavedHalo(
      id: 'AA:BB',
      name: 'Halo',
      password: 'p' * 32,
      alarmArmed: true,
      tapCode: 'SLSLS',
    );
    controller = create();
    await controller.load();
    await controller.connect();
    expect(controller.alarmTriggers, 3);
    controller.dismissAlarmRecap();
    expect(controller.alarmTriggers, 0);
    expect(controller.lightOn, isFalse);
    device.push([3, 1, 1, 1]);
    await pumpEventQueue();
    expect(controller.lightOn, isTrue);
    expect(controller.serial, 'SH2DEMO0001');
    controller.dispose();
  });

  test('the demo mode runs on a simulated device and stores nothing', () async {
    controller = HaloController(
      store: store,
      connector: (id) async => throw Sh2LinkException('no Bluetooth'),
    );
    await controller.load();
    await controller.startDemo();
    expect(controller.phase, HaloPhase.ready);
    expect(controller.demo, isTrue);
    await controller.setLight(true);
    expect(controller.lightOn, isTrue);
    expect(store.halo, isNull);
    await controller.exitDemo();
    expect(controller.phase, HaloPhase.unpaired);
    expect(controller.log, isNotEmpty);
    controller.dispose();
  });

  test('the clock and the log follow the injected time', () async {
    device = MockDevice();
    final noon = DateTime(2026, 12, 20, 13, 45);
    controller = HaloController(
      store: store,
      connector: (id) async => MockLink(device),
      clock: () => noon,
    );
    await controller.load();
    await controller.connect(id: 'AA:BB');
    await controller.showClock();
    expect(device.commands.last.sublist(0, 7), [1, 28, 13, 128, 255, 128, 45]);
    expect(controller.log.last.time, noon);
    controller.dispose();
  });
}
