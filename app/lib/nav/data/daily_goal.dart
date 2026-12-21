import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../core/settings.dart';

enum GoalKind { distance, time }

/// What was ridden on one day.
class DayTotal {
  const DayTotal({this.metres = 0, this.seconds = 0});
  final double metres;

  /// Time spent moving.
  final int seconds;
}

/// A distance, or a riding time, to reach each day.
///
/// The days' totals are kept here, apart from the saved rides: deleting a ride from the list
/// does not take back what was ridden.
class DailyGoal extends ChangeNotifier {
  DailyGoal(this.store, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    try {
      final json = jsonDecode(store.read(_key) ?? '{}') as Map<String, dynamic>;
      _enabled = json['enabled'] as bool? ?? false;
      _kind = GoalKind.values.byName(json['kind'] as String? ?? 'distance');
      _metres = (json['metres'] as num?)?.toDouble() ?? _metres;
      _minutes = json['minutes'] as int? ?? _minutes;
      _reachedOn = json['reachedOn'] as String?;
      for (final MapEntry(:key, :value)
          in (json['days'] as Map<String, dynamic>? ?? const {}).entries) {
        _days[key] = switch (value) {
          [final num metres, final int seconds] => DayTotal(
            metres: metres.toDouble(),
            seconds: seconds,
          ),
          _ => throw FormatException('Day $key is not [metres, seconds]: $value'),
        };
      }
    } on Object {
      _days.clear(); // Unreadable after an update: start over rather than fail to open.
    }
  }

  final KeyValueStore store;
  final DateTime Function() _clock;
  static const _key = 'goal';
  static const _daysKept = 35;

  /// Off, nothing is counted towards [reached] and the goal card shows an empty ring.
  bool get enabled => _enabled;
  bool _enabled = false;

  GoalKind get kind => _kind;
  GoalKind _kind = GoalKind.distance;

  /// The distance goal in metres.
  double get metres => _metres;
  double _metres = 20000;

  /// The time goal.
  Duration get time => Duration(minutes: _minutes);
  int _minutes = 60;

  /// Fires once on the day the goal is first reached.
  Stream<void> get reached => _reached.stream;
  final _reached = StreamController<void>.broadcast();

  String? _reachedOn;
  final _days = <String, DayTotal>{};
  DayTotal _live = const DayTotal();

  /// Today's rides, the one under way included.
  DayTotal get today => totalOn(_clock());

  /// What was ridden on the day of [date]; today includes the ride under way.
  DayTotal totalOn(DateTime date) {
    final saved = _days[_day(date)] ?? const DayTotal();
    if (_day(date) != _day(_clock())) return saved;
    return DayTotal(metres: saved.metres + _live.metres, seconds: saved.seconds + _live.seconds);
  }

  /// The seven days ending today, oldest first, for a week of rings.
  List<({DateTime day, DayTotal total, double progress})> get week {
    final now = _clock();
    return [
      for (var i = 6; i >= 0; i--)
        () {
          final day = DateTime(now.year, now.month, now.day - i);
          final total = totalOn(day);
          return (day: day, total: total, progress: _progress(total));
        }(),
    ];
  }

  /// From 0 to 1; 0 while the goal is off.
  double get progress => _enabled ? _progress(today) : 0;

  /// For the device's goal card.
  int get percent => (progress * 100).floor();

  double _progress(DayTotal total) {
    final done = _kind == GoalKind.distance
        ? total.metres / _metres
        : total.seconds / (_minutes * 60);
    return done.isFinite ? done.clamp(0.0, 1.0) : 0;
  }

  Future<void> setEnabled(bool enabled) => _change(() => _enabled = enabled);
  Future<void> setKind(GoalKind kind) => _change(() => _kind = kind);

  /// Sets the distance goal, from 1 to 500 km.
  Future<void> setMetres(double metres) => _change(() => _metres = metres.clamp(1000.0, 500000.0));

  /// Sets the time goal, from 5 minutes to 24 hours.
  Future<void> setTime(Duration time) => _change(() => _minutes = time.inMinutes.clamp(5, 1440));

  /// The ride under way, so far. It counts for today until [addRide] replaces it.
  void setLive(RideMetrics metrics) {
    _live = DayTotal(metres: metrics.distance, seconds: metrics.moving.inSeconds);
    notifyListeners();
    _check();
  }

  /// Counts a finished ride on the day it ended, and forgets the ride under way.
  Future<void> addRide(RideSummary ride) async {
    _live = const DayTotal();
    final day = _day(ride.end);
    final before = _days[day] ?? const DayTotal();
    _days[day] = DayTotal(
      metres: before.metres + ride.metrics.distance,
      seconds: before.seconds + ride.metrics.moving.inSeconds,
    );
    final oldest = _day(_clock().subtract(const Duration(days: _daysKept)));
    _days.removeWhere((key, _) => key.compareTo(oldest) < 0);
    notifyListeners();
    _check();
    await _save();
  }

  /// Forgets the ride under way without counting it.
  void discardLive() {
    _live = const DayTotal();
    notifyListeners();
  }

  Future<void> _change(void Function() change) async {
    change();
    notifyListeners();
    _check();
    await _save();
  }

  void _check() {
    final day = _day(_clock());
    if (!_enabled || _reachedOn == day || progress < 1) return;
    _reachedOn = day;
    _reached.add(null);
    unawaited(_save());
  }

  Future<void> _save() => store.write(
    _key,
    jsonEncode({
      'enabled': _enabled,
      'kind': _kind.name,
      'metres': _metres,
      'minutes': _minutes,
      'reachedOn': _reachedOn,
      'days': {
        for (final MapEntry(:key, :value) in _days.entries)
          key: [value.metres.round(), value.seconds],
      },
    }),
  );

  static String _day(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    unawaited(_reached.close());
    super.dispose();
  }
}
