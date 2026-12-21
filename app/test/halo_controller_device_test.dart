// HaloController on a connected device: commands, taps, readings, the demo mode and the clock.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/halo/data/halo_store.dart';
import 'package:openhalo/halo/halo_connection.dart' show HaloPhase;
import 'package:openhalo/halo/halo_controller.dart';
import 'package:openhalo/halo/tap_shortcuts.dart' show HaloAction;
import 'package:sh2_core/sh2_core.dart';
import 'package:sh2_core/simulator.dart';

import 'support/fakes.dart';

/// A device whose Bluetooth writes fail while [failing] is set, as when the link breaks.
class FailingDevice extends MockDevice {
  bool failing = false;
  @override
  Future<void> write(String characteristic, Uint8List value) async {
    if (failing) throw StateError('write failed');
    return super.write(characteristic, value);
  }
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
