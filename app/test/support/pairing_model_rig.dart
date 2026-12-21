// Helpers for the tests of the pairing view model, which run against the simulated device.

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/halo/halo_controller.dart';
import 'package:openhalo/ui/features/pairing/view_models/pairing_step.dart';
import 'package:openhalo/ui/features/pairing/view_models/pairing_view_model.dart';

import 'harness.dart';

final noticedAt = DateTime(2026, 5, 3, 7, 52);

/// A view model over the collaborators of [h], with short pauses.
PairingViewModel pairingModel(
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
    clock: () => noticedAt,
    quietPause: quietPause,
    noticePause: noticePause,
  );
  addTearDown(model.dispose);
  return model;
}

/// Lets the microtasks and short waits of the simulated device run.
Future<void> idle([int ms = 20]) => Future<void>.delayed(Duration(milliseconds: ms));

/// Waits, for at most five seconds, until [done] holds.
Future<void> until(bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await idle(50);
  }
  await idle(60);
}

/// Every step the model showed, in order, without repeats.
List<PairingStep> recordSteps(PairingViewModel model) {
  final seen = <PairingStep>[model.step];
  model.addListener(() {
    final step = model.step;
    if (step.id != seen.last.id) seen.add(step);
  });
  return seen;
}
