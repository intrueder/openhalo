// HaloController connections: reconnecting, losing the link, failures and how they are worded.
import 'dart:async';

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

/// Waits, for at most five seconds, until [done] holds.
Future<void> until(bool Function() done) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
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
    // The attempt after the drop waits for [reconnect]: however slowly the test runs, it sees
    // the phase in between, and then it waits for the phase it expects rather than for a time.
    final reconnect = Completer<void>();
    var links = 0;
    controller = HaloController(
      store: store,
      connector: (id) async {
        if (links++ > 0) await reconnect.future;
        return MockLink(device);
      },
      autoReconnect: true,
      retryDelays: const [Duration(milliseconds: 10)],
    );
    await controller.load();
    await controller.connect(id: 'AA:BB');
    await device.reboot();
    await pumpEventQueue();
    expect(controller.phase, HaloPhase.disconnected);
    reconnect.complete();
    // Ready comes before the attempt has set the device up; it ends when it no longer retries.
    await until(() => controller.phase == HaloPhase.ready && !controller.retrying);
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
}
