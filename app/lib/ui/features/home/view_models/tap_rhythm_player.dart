import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/haptics.dart';

/// Waits for a while; [Future.delayed] in the app, something quicker in tests.
typedef Delay = Future<void> Function(Duration duration);

/// Plays a tap code ('S' for short, 'L' for long) as a rhythm: a vibration and a lit ring for
/// each tap, long taps longer, with a dark pause between them.
class TapRhythmPlayer extends ChangeNotifier {
  TapRhythmPlayer({this.haptics = const Haptics(), Delay? delay})
    : _delay = delay ?? Future<void>.delayed;

  final Haptics haptics;
  final Delay _delay;

  /// Before the first tap.
  static const leadIn = Duration(milliseconds: 400);

  /// How long the ring stays lit for a short and for a long tap.
  static const shortLit = Duration(milliseconds: 140);
  static const longLit = Duration(milliseconds: 480);

  /// The dark pause after each tap.
  static const gap = Duration(milliseconds: 260);

  int? _playing;
  bool _lit = false;

  /// Counts the runs, so that a new one, [stop] or [dispose] ends the one before.
  int _run = 0;
  bool _disposed = false;

  /// The index of the tap being played, or null when nothing plays.
  int? get playing => _playing;

  /// The ring is lit for the tap being played.
  bool get lit => _lit;

  /// Plays [code] from the start, ending any run still going. Completes when the run is over or
  /// was ended.
  Future<void> play(String code) async {
    final run = ++_run;
    bool stopped() => _disposed || run != _run;
    await _delay(leadIn);
    for (var i = 0; i < code.length; i++) {
      if (stopped()) return;
      final long = code[i].toUpperCase() == 'L';
      unawaited(long ? haptics.medium() : haptics.light());
      _playing = i;
      _lit = true;
      notifyListeners();
      await _delay(long ? longLit : shortLit);
      if (stopped()) return;
      _lit = false;
      notifyListeners();
      await _delay(gap);
    }
    if (stopped()) return;
    _playing = null;
    notifyListeners();
  }

  /// Ends the run going on, if any, and leaves the ring dark.
  void stop() {
    _run++;
    if (_playing == null && !_lit) return;
    _playing = null;
    _lit = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _run++;
    _disposed = true;
    super.dispose();
  }
}
