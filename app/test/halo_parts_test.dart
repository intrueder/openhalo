import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/core/generation.dart';
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/halo/data/halo_store.dart';
import 'package:openhalo/halo/halo_auth.dart';
import 'package:openhalo/halo/halo_log.dart';
import 'package:openhalo/halo/tap_shortcuts.dart';
import 'package:sh2_core/sh2_core.dart';
import 'package:sh2_core/simulator.dart';

void main() {
  group('HaloLog', () {
    test('keeps the latest lines, which the screens cannot change', () {
      final log = HaloLog(clock: () => DateTime(2026, 12, 20, 9));
      for (var i = 0; i < HaloLog.limit + 5; i++) {
        log.note(LogKind.app, '$i');
      }
      expect(log.entries, hasLength(HaloLog.limit));
      expect(log.entries.first.text, '5');
      expect(log.entries.last.time, DateTime(2026, 12, 20, 9));
      expect(log.entries.clear, throwsUnsupportedError);
    });

    test('writes traffic in hex and leaves out the card requests', () {
      final log = HaloLog();
      final ticks = log.tick.value;
      log.traffic(Sh2Traffic.event, Uint8List.fromList([Sh2EventType.cardRequest, 3]));
      expect(log.entries, isEmpty);
      log.traffic(Sh2Traffic.command, Uint8List.fromList([1, 28, 255]));
      expect(log.entries.single.kind, LogKind.command);
      expect(log.entries.single.text, '01 1c ff');
      expect(log.tick.value, ticks + 1);
    });

    test('takes no more lines once disposed', () {
      final log = HaloLog()..dispose();
      log.note(LogKind.app, 'late');
      expect(log.entries, isEmpty);
    });
  });

  group('TapShortcuts', () {
    test('a chosen action wins over the default, an unknown one falls back to it', () async {
      final settings = AppSettings(MemoryStore());
      final shortcuts = TapShortcuts(settings);
      expect(shortcuts.actionFor('sl'), HaloAction.horn);
      expect(shortcuts.actionFor('sss'), HaloAction.none);
      await shortcuts.set('sl', HaloAction.battery);
      expect(shortcuts.actionFor('sl'), HaloAction.battery);
      await settings.setTapAction('ll', 'removed-action');
      expect(shortcuts.actionFor('ll'), HaloAction.battery, reason: 'the default of ll');
    });
  });

  test('Generation tells current work from work given up', () {
    final attempts = Generation();
    final first = attempts.token;
    expect(attempts.isCurrent(first), isTrue);
    attempts.advance();
    expect(attempts.isCurrent(first), isFalse);
    expect(attempts.isCurrent(attempts.token), isTrue);
  });

  group('authenticateHalo', () {
    Future<(MockDevice, Sh2Session)> linked(String password) async {
      final device = MockDevice(password: password);
      final session = Sh2Session(device);
      await session.establishLink();
      return (device, session);
    }

    Future<AuthOutcome> run(
      Sh2Session session, {
      SavedHalo? saved,
      String? typed,
      void Function()? checkpoint,
    }) => authenticateHalo(
      session,
      id: 'AA:BB',
      name: 'Picked',
      saved: saved,
      typed: typed,
      checkpoint: checkpoint ?? () {},
    );

    final saved = SavedHalo(
      id: 'AA:BB',
      name: 'Mine',
      password: 'p' * 32,
      tapCode: 'SLS',
      awaitingReboot: true,
    );

    test('the saved password first; a recovery ends with it', () async {
      final (_, session) = await linked('p' * 32);
      final outcome = await run(session, saved: saved);
      expect(outcome, isA<SavedPasswordAccepted>());
      outcome as SavedPasswordAccepted;
      expect(outcome.recovered, isTrue);
      expect(outcome.halo.awaitingReboot, isFalse);
    });

    test('then the typed password, under the picked name', () async {
      final (_, session) = await linked('typed in');
      final outcome = await run(session, typed: 'typed in');
      expect(outcome, isA<TypedPasswordAccepted>());
      expect((outcome as TypedPasswordAccepted).halo.name, 'Picked');
    });

    test('an un-paired device keeps the saved name, password and tap code', () async {
      final (_, session) = await linked('');
      final outcome = await run(session, saved: saved);
      expect(outcome, isA<DeviceUnpaired>());
      final halo = (outcome as DeviceUnpaired).halo;
      expect((halo.name, halo.password, halo.tapCode), ('Mine', 'p' * 32, 'SLS'));
      expect(outcome.recovered, isTrue);
    });

    test('a device with an unknown password is locked', () async {
      final (_, session) = await linked('x' * 32);
      expect(await run(session, typed: 'wrong'), isA<DeviceLocked>());
    });

    test('an attempt given up stops before the next password', () async {
      final (device, session) = await linked('');
      final given = StateError('given up');
      await expectLater(
        run(session, saved: saved, checkpoint: () => throw given),
        throwsA(same(given)),
      );
      final tries = device.commands.where(
        (c) => c[0] == Sh2Service.auth && c[1] == Sh2AuthOp.authenticate,
      );
      expect(tries, hasLength(1));
    });
  });
}
