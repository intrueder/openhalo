// The pairing view model with a halo locked by another app: recovery, or a typed password.

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/halo/data/halo_store.dart';
import 'package:openhalo/halo/halo_connection.dart' show HaloPhase;
import 'package:openhalo/halo/halo_controller.dart';
import 'package:openhalo/ui/features/pairing/view_models/pairing_step.dart';
import 'package:sh2_core/simulator.dart';

import 'support/harness.dart';
import 'support/pairing_model_rig.dart';
import 'support/pairing_samples.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a locked device: confirm, erase, restart, finish by hand', () async {
    final h = Harness(
      devicePassword: lockedPassword,
      settings: await onboardedSettings(),
      scanner: FakeHaloScanner(results: const [nearHalo]),
    );
    addTearDown(h.dispose);
    final model = pairingModel(h, noticePause: const Duration(hours: 1));
    await idle();

    await model.pick(nearHalo);
    await until(() => h.halo.phase == HaloPhase.locked);
    expect(model.step, isA<PairingLocked>());
    expect(model.handlesBack, isFalse);

    final seen = recordSteps(model);
    await model.erase();
    await until(() => h.halo.phase == HaloPhase.awaitingReboot);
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
    await idle();
    expect(h.halo.phase, HaloPhase.awaitingReboot);
    expect(model.step, isA<PairingFinishByHand>().having((s) => s.notYet, 'notYet', true));

    await h.device.reboot();
    await model.finishByHand();
    await until(() => h.halo.phase == HaloPhase.ready);
    expect(h.halo.justRecovered, isTrue);
    expect(model.step, isA<PairingRestartNoticed>().having((s) => s.at, 'at', noticedAt));

    model.continueAfterNotice();
    expect(model.step, isA<PairingPaired>());

    model.acknowledgePaired();
    await idle();
    expect(h.halo.justPaired, isFalse);
    expect(h.store.halo!.awaitingReboot, isFalse);
    expect(model.step, isA<PairingDone>());
  });

  test('the restart notice gives way to the celebration by itself', () async {
    final h = Harness(
      devicePassword: lockedPassword,
      settings: await onboardedSettings(),
      scanner: FakeHaloScanner(results: const [nearHalo]),
    );
    addTearDown(h.dispose);
    const pause = Duration(milliseconds: 300);
    final model = pairingModel(h, noticePause: pause);
    await idle();
    await model.pick(nearHalo);
    await until(() => h.halo.phase == HaloPhase.locked);
    await model.erase();
    await until(() => h.halo.phase == HaloPhase.awaitingReboot);

    // Each step is noted with the time it was entered, so the test does not race the pause:
    // however slowly it runs, it sees the notice and how long the notice stayed.
    final clock = Stopwatch()..start();
    final shown = <(PairingStep, Duration)>[];
    model.addListener(() {
      if (shown.isEmpty || shown.last.$1.id != model.step.id) {
        shown.add((model.step, clock.elapsed));
      }
    });
    await h.device.reboot();
    await model.finishByHand();
    await until(() => model.step is PairingPaired);

    final notice = shown.indexWhere((s) => s.$1 is PairingRestartNoticed);
    expect(notice, isNot(-1), reason: 'the notice was shown');
    expect(shown.skip(notice + 1).map((s) => s.$1), [isA<PairingPaired>()]);
    // A timer does not fire early; a little slack covers the clocks' resolution.
    expect(shown[notice + 1].$2 - shown[notice].$2, greaterThanOrEqualTo(pause * 0.9));
  });

  test('a locked device can be left alone', () async {
    final h = Harness(
      devicePassword: lockedPassword,
      settings: await onboardedSettings(),
      scanner: FakeHaloScanner(results: const [nearHalo]),
    );
    addTearDown(h.dispose);
    final model = pairingModel(h);
    await idle();
    await model.pick(nearHalo);
    await until(() => h.halo.phase == HaloPhase.locked);

    await model.leaveLocked();
    await until(() => h.halo.phase == HaloPhase.unpaired);
    expect(h.store.halo, isNull);
    expect(model.step, isA<PairingFound>());
  });

  test('the recovery can be stopped after the erase', () async {
    final h = Harness(
      devicePassword: lockedPassword,
      settings: await onboardedSettings(),
      scanner: FakeHaloScanner(results: const [nearHalo]),
    );
    addTearDown(h.dispose);
    final model = pairingModel(h);
    await idle();
    await model.pick(nearHalo);
    await until(() => h.halo.phase == HaloPhase.locked);
    await model.erase();
    await until(() => h.halo.phase == HaloPhase.awaitingReboot);
    model.reportStuck();

    await model.stopRecovery();
    await until(() => h.halo.phase == HaloPhase.unpaired);
    expect(model.step, isA<PairingFound>());
  });

  test('a locked device pairs with a typed password', () async {
    final h = Harness(
      devicePassword: 'A7F29C',
      settings: await onboardedSettings(),
      scanner: FakeHaloScanner(results: const [nearHalo]),
    );
    addTearDown(h.dispose);
    final model = pairingModel(h);
    await idle();
    await model.pick(nearHalo);
    await until(() => h.halo.phase == HaloPhase.locked);

    model.enterPassword();
    expect(model.step, isA<PairingPassword>());
    expect(model.handlesBack, isTrue);
    model.back();
    expect(model.step, isA<PairingLocked>());
    model.enterPassword();

    await model.submitPassword('wrong');
    await until(() => h.halo.error != null);
    expect(h.halo.phase, HaloPhase.locked);
    expect(model.step, isA<PairingPassword>());
    expect(model.alert, 'The device did not accept that password.');

    model.dismissAlert();
    expect(h.halo.error, isNull);
    expect(model.alert, isNull);

    await model.submitPassword('A7F29C');
    await until(() => h.halo.phase == HaloPhase.ready);
    expect(h.store.halo!.password, 'A7F29C');
    expect(model.step, isA<PairingPaired>());
  });

  test('recovery with a controller that watches for the restart', () async {
    final device = MockDevice(password: lockedPassword);
    final store = TransientHaloStore()
      ..halo = SavedHalo(
        id: nearHalo.id,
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
    await idle(300);
    final h = Harness(settings: await onboardedSettings());
    addTearDown(h.dispose);
    final model = pairingModel(h, halo: halo);
    await idle();

    expect(halo.retrying, isTrue);
    expect(model.step, isA<PairingAwaitingRestart>().having((s) => s.watching, 'watching', true));
  });
}
