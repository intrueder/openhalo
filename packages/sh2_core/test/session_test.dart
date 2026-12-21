import 'dart:async';
import 'dart:typed_data';

import 'package:sh2_core/sh2_core.dart';
import 'package:test/test.dart';

import 'package:sh2_core/simulator.dart';

void main() {
  final password = 'A' * 32;

  test('first pairing: empty password, then a new one is stored', () async {
    final device = MockDevice();
    final session = Sh2Session(device);
    await session.establishLink();
    expect(await session.authenticate(const []), isTrue);
    await session.setPassword(password.codeUnits);
    expect(String.fromCharCodes(device.flashPassword), password);
  });

  test('reconnecting with the saved password gives access to commands', () async {
    final device = MockDevice(password: password);
    final session = Sh2Session(device);
    await session.establishLink();
    expect(session.authenticated, isFalse);
    expect(await session.authenticate(password.codeUnits), isTrue);
    expect(session.authenticated, isTrue);
    expect((await session.getVersions()).firmware, '2.2.5.0');
    final state = await session.getState();
    expect(state.batteryPercent, 87);
    await session.send(Sh2Commands.frontLight(on: true));
    await session.configureAlarm(armed: true, tapCode: TapCode.parse('SLS'));
    expect(device.commands.last, [3, 3, 9, 8, 7, 6, 0x02, 3, 1, 0]);
  });

  test('a wrong password is rejected and another can be tried on the same link', () async {
    final device = MockDevice(password: password);
    final session = Sh2Session(device);
    await session.establishLink();
    expect(await session.authenticate(('B' * 32).codeUnits), isFalse);
    expect(await session.authenticate(const []), isFalse);
    expect(await session.authenticate(password.codeUnits), isTrue);
  });

  test('commands before authentication are denied', () async {
    final session = Sh2Session(MockDevice(password: password));
    await session.establishLink();
    expect(
      () => session.send(Sh2Commands.frontLight(on: true), step: 'light'),
      throwsA(isA<Sh2CommandException>().having((e) => e.returnCode, 'code', ReturnCode.denied)),
    );
  });

  test('recovery: reset, reboot, pair again with a new password', () async {
    final device = MockDevice(password: 'unknown-password-of-official-app');
    var session = Sh2Session(device);
    await session.resetPassword();
    // Until the reboot the old password is still in RAM, so the empty one does not work yet.
    await session.establishLink();
    expect(await session.authenticate(const []), isFalse);
    await session.close();

    await device.reboot();
    session = Sh2Session(device);
    await session.establishLink();
    expect(await session.authenticate(const []), isTrue);
    await session.setPassword(password.codeUnits);

    await device.reboot();
    session = Sh2Session(device);
    await session.establishLink();
    expect(await session.authenticate(password.codeUnits), isTrue);
  });

  test('resetPassword refuses to run after the handshake', () async {
    final session = Sh2Session(MockDevice());
    await session.establishLink();
    expect(session.resetPassword, throwsA(isA<Sh2Exception>()));
  });

  test('concurrent commands are serialized', () async {
    final device = MockDevice();
    final session = Sh2Session(device);
    await session.establishLink();
    await session.authenticate(const []);
    await Future.wait([
      session.send(Sh2Commands.frontLight(on: true)),
      session.send(Sh2Commands.frontLight(on: false)),
      session.getState(),
    ]);
    expect(device.commands.sublist(device.commands.length - 3), [
      [1, 4, 1, 0],
      [1, 4, 0, 0],
      [4, 1],
    ]);
  });

  test('a silent device times out, and the session keeps working afterwards', () async {
    final device = MockDevice();
    final session = Sh2Session(device, replyTimeout: const Duration(milliseconds: 50));
    await session.establishLink();
    await session.authenticate(const []);
    device.silent = true;
    await expectLater(session.getState(), throwsA(isA<Sh2TimeoutException>()));
    device.silent = false;
    expect((await session.getState()).batteryPercent, 87);
  });

  test('a reply that comes after its timeout is not taken for the next reply', () async {
    final device = MockDevice();
    final session = Sh2Session(device, replyTimeout: const Duration(milliseconds: 100));
    await session.establishLink();
    await session.authenticate(const []);
    device.replyDelay = const Duration(milliseconds: 150);
    await expectLater(session.getVersions(), throwsA(isA<Sh2TimeoutException>()));
    // The versions reply arrives while getState waits for its own.
    device.replyDelay = const Duration(milliseconds: 80);
    expect((await session.getState()).batteryPercent, 87);
  });

  test('a dropped link fails the pending command and later ones', () async {
    final device = MockDevice();
    final session = Sh2Session(device);
    await session.establishLink();
    await session.authenticate(const []);
    device.silent = true;
    final pending = session.getState();
    final failed = expectLater(pending, throwsA(isA<Sh2Exception>()));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await device.reboot();
    await failed;
    expect(session.getState(), throwsA(isA<Sh2Exception>()));
  });

  test('a link that closes while a command is written fails only that command', () async {
    final device = _HeldWrites();
    final session = Sh2Session(device);
    await session.establishLink();
    await session.authenticate(const []);
    final held = device.hold = Completer<void>();
    final pending = session.getState();
    final failed = expectLater(pending, throwsA(isA<Sh2LinkException>()));
    await pumpEventQueue();
    await session.close();
    await pumpEventQueue();
    held.complete();
    await failed;
  });

  test('unsolicited messages arrive decrypted on events', () async {
    final device = MockDevice();
    final session = Sh2Session(device);
    await session.establishLink();
    await session.authenticate(const []);
    final event = session.events.first;
    device.push([4, 80, 21, 0]);
    expect(await event, Uint8List.fromList([4, 80, 21, 0]));
  });
}

/// A device whose writes wait for [hold] while it is set, and then go nowhere, as on a link
/// that closed in between.
class _HeldWrites extends MockDevice {
  Completer<void>? hold;

  @override
  Future<void> write(String characteristic, Uint8List value) async {
    final held = hold;
    if (held == null) return super.write(characteristic, value);
    await held.future;
  }
}
