// The pairing view model while it searches and connects, and when the halo is out of range.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/halo/data/halo_link.dart';
import 'package:openhalo/halo/data/halo_store.dart';
import 'package:openhalo/halo/halo_connection.dart' show HaloPhase;
import 'package:openhalo/halo/halo_controller.dart';
import 'package:openhalo/ui/features/pairing/view_models/pairing_step.dart';
import 'package:openhalo/ui/features/pairing/view_models/pairing_view_model.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/harness.dart';
import 'support/pairing_model_rig.dart';
import 'support/pairing_samples.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('searching, the explanation while it goes on, nothing found, a quiet retry', () async {
    final scanner = FakeHaloScanner()..hold = true;
    final h = Harness(settings: await onboardedSettings(), scanner: scanner);
    addTearDown(h.dispose);
    final model = pairingModel(h, quietPause: const Duration(milliseconds: 100));
    await idle();
    expect(scanner.scanning, isTrue);
    expect(model.step, isA<PairingSearching>());

    model.showHelp();
    expect(model.step, isA<PairingNotFound>().having((s) => s.searching, 'searching', true));

    // The search ends with nothing: the explanation stays, and it searches again by itself.
    await scanner.stop();
    expect(model.step, isA<PairingNotFound>().having((s) => s.searching, 'searching', false));
    await idle(200);
    expect(scanner.scanning, isTrue);
    expect(model.step, isA<PairingNotFound>().having((s) => s.searching, 'searching', true));

    scanner
      ..hold = false
      ..results = const [nearHalo];
    model.searchAgain();
    await idle();
    expect(model.step, isA<PairingFound>().having((s) => s.searching, 'searching', false));
  });

  test('an empty search shows the reasons, and searches again by itself', () async {
    final scanner = FakeHaloScanner();
    final h = Harness(settings: await onboardedSettings(), scanner: scanner);
    addTearDown(h.dispose);
    final model = pairingModel(h, quietPause: const Duration(milliseconds: 100));
    await idle();
    // A finished search that found nothing shows the reasons at once.
    expect(model.step, isA<PairingNotFound>().having((s) => s.searching, 'searching', false));

    scanner.results = const [nearHalo];
    await idle(200);
    expect(model.step, isA<PairingFound>());
  });

  test('dispose cancels the quiet search', () async {
    final scanner = FakeHaloScanner();
    final h = Harness(settings: await onboardedSettings(), scanner: scanner);
    addTearDown(h.dispose);
    final model = PairingViewModel(
      halo: h.halo,
      scanner: scanner,
      permissions: h.permissions,
      settings: h.settings,
      quietPause: const Duration(milliseconds: 100),
    );
    await idle();
    scanner.hold = true;
    model.dispose();
    await idle(200);
    expect(scanner.scanning, isFalse);
  });

  test('connecting shows the device, and cancel returns to the search', () async {
    final never = Completer<HaloLink>();
    final halo = HaloController(store: TransientHaloStore(), connector: (id) => never.future);
    addTearDown(halo.dispose);
    final h = Harness(
      settings: await onboardedSettings(),
      scanner: FakeHaloScanner(results: const [nearHalo]),
    );
    addTearDown(h.dispose);
    final model = pairingModel(h, halo: halo);
    await idle();

    unawaited(model.pick(nearHalo));
    await idle();
    expect(halo.phase, HaloPhase.connecting);
    expect(
      model.step,
      isA<PairingConnecting>()
          .having((s) => s.task, 'task', PairingTask.pairing)
          .having((s) => s.name, 'name', nearLabel)
          .having((s) => s.canCancel, 'canCancel', true),
    );
    expect(model.handlesBack, isTrue);

    await model.cancelConnecting();
    await idle();
    expect(halo.phase, HaloPhase.unpaired);
    // Stopping half-way makes the connection fail; that failure is not shown.
    expect(halo.error, isNull);
    expect(model.alert, isNull);
    expect(model.step, isA<PairingFound>());
  });

  test('out of range: retry, the failure, forgetting', () async {
    final store = TransientHaloStore()
      ..halo = SavedHalo(id: nearHalo.id, name: 'Commuter', password: 'p' * 32);
    final halo = HaloController(
      store: store,
      connector: (id) async => throw Sh2LinkException('out of range'),
    );
    addTearDown(halo.dispose);
    await halo.load();
    final h = Harness();
    addTearDown(h.dispose);
    final model = pairingModel(h, halo: halo);
    await idle();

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
    await idle();
    expect(halo.phase, HaloPhase.disconnected);
    expect(model.alert, 'out of range');

    model.dismissAlert();
    expect(halo.error, isNull);
    expect(model.alert, isNull);

    await model.forget();
    await idle();
    expect(halo.phase, HaloPhase.unpaired);
    expect(store.halo, isNull);
    expect(model.step, isA<PairingWelcome>());
  });

  test('out of range with automatic attempts says so', () async {
    final store = TransientHaloStore()
      ..halo = SavedHalo(id: nearHalo.id, name: 'Commuter', password: 'p' * 32);
    final halo = HaloController(
      store: store,
      connector: (id) async => throw Sh2LinkException('out of range'),
      autoReconnect: true,
      retryDelays: const [Duration.zero, Duration.zero, Duration.zero, Duration(hours: 1)],
    );
    addTearDown(halo.dispose);
    await halo.load();
    await idle(100);
    final h = Harness();
    addTearDown(h.dispose);
    final model = pairingModel(h, halo: halo);
    await idle();

    expect(halo.error, isNull, reason: 'a failed automatic attempt shows no alert');
    expect(model.alert, isNull);
    expect(
      model.step,
      isA<PairingOutOfRange>()
          .having((s) => s.retrying, 'retrying', true)
          .having((s) => s.automatic, 'automatic', true),
    );
  });
}
