import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/core/haptics.dart';
import 'package:openhalo/ui/features/home/view_models/tap_rhythm_player.dart';

/// Counts the vibrations instead of making them.
class FakeHaptics extends Haptics {
  final felt = <String>[];

  @override
  Future<void> light() async => felt.add('light');

  @override
  Future<void> medium() async => felt.add('medium');
}

/// Delays that end only when the test says so.
class Waits {
  final _pending = <(Duration, Completer<void>)>[];

  Future<void> call(Duration duration) {
    final done = Completer<void>();
    _pending.add((duration, done));
    return done.future;
  }

  /// The delay asked for last.
  Duration get current => _pending.last.$1;

  /// Delays not ended yet.
  int get count => _pending.length;

  /// Ends the oldest delay still going and lets the player run on to its next one.
  Future<void> next() async {
    _pending.removeAt(0).$2.complete();
    await settle();
  }
}

/// Lets the player's awaits run.
Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeHaptics haptics;
  late Waits waits;
  late TapRhythmPlayer player;

  setUp(() {
    haptics = FakeHaptics();
    waits = Waits();
    player = TapRhythmPlayer(haptics: haptics, delay: waits.call);
  });

  test('plays each tap after a lead-in, long taps longer', () async {
    final states = <(int?, bool)>[];
    player.addListener(() => states.add((player.playing, player.lit)));
    final done = player.play('SL');
    await settle();

    expect(waits.current, const Duration(milliseconds: 400));
    expect(player.playing, isNull);
    await waits.next();
    expect((player.playing, player.lit), (0, true));
    expect(haptics.felt, ['light']);
    expect(waits.current, const Duration(milliseconds: 140));

    await waits.next();
    expect((player.playing, player.lit), (0, false));
    expect(waits.current, const Duration(milliseconds: 260));

    await waits.next();
    expect((player.playing, player.lit), (1, true));
    expect(haptics.felt, ['light', 'medium']);
    expect(waits.current, const Duration(milliseconds: 480));

    await waits.next();
    expect(waits.current, const Duration(milliseconds: 260));
    await waits.next();
    await done;
    expect((player.playing, player.lit), (null, false));
    expect(states, [(0, true), (0, false), (1, true), (1, false), (null, false)]);
  });

  test('lower-case letters count too', () async {
    unawaited(player.play('l'));
    await settle();
    await waits.next();
    expect(haptics.felt, ['medium']);
    expect(waits.current, const Duration(milliseconds: 480));
  });

  test('a new run ends the one before', () async {
    unawaited(player.play('SS'));
    await settle();
    await waits.next();
    expect(player.playing, 0);

    unawaited(player.play('L'));
    await settle();
    // The first run's lit delay ends; it must not go on.
    expect(waits.count, 2);
    await waits.next();
    expect((player.playing, player.lit), (0, true));
    expect(haptics.felt, ['light']);

    await waits.next();
    expect((player.playing, player.lit), (0, true));
    expect(haptics.felt, ['light', 'medium']);
  });

  test('stop leaves the ring dark and ends the run', () async {
    unawaited(player.play('SS'));
    await settle();
    await waits.next();
    var notified = 0;
    player.addListener(() => notified++);

    player.stop();
    expect((player.playing, player.lit), (null, false));
    expect(notified, 1);
    await waits.next();
    expect(waits.count, 0);
    expect(haptics.felt, ['light']);

    player.stop();
    expect(notified, 1);
  });

  test('ends quietly when disposed while playing', () async {
    unawaited(player.play('S'));
    await settle();
    player.dispose();
    // Would throw if the player told its listeners after being disposed.
    await waits.next();
    expect(haptics.felt, isEmpty);
  });
}
