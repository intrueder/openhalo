import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/app_scope.dart';
import '../../../../nav/data/daily_goal.dart';
import '../../../../nav/format.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_face.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/halo/halo_widgets.dart';
import '../../../core/theme/tokens.dart';

const _metresPerMile = 1609.344;

/// A goal in whole kilometres or miles when it is one, else with one decimal: "20 km".
Quantity formatGoalDistance(double metres, {required bool metric}) {
  final tenths = (metres / (metric ? 1000 : _metresPerMile) * 10).round();
  return Quantity(
    tenths % 10 == 0 ? '${tenths ~/ 10}' : (tenths / 10).toStringAsFixed(1),
    metric ? 'km' : 'mi',
  );
}

/// The distance goal one step up or down from [metres]: to the next whole kilometre or mile up
/// to 20, to the next multiple of 5 beyond.
double stepGoalDistance(double metres, {required bool up, required bool metric}) {
  final unit = metric ? 1000.0 : _metresPerMile;
  // A goal set in the other unit is not a whole number in this one.
  final below = (metres / unit + 1e-6).floor(), above = (metres / unit - 1e-6).ceil();
  final next = up
      ? (below < 20 ? below + 1 : (below ~/ 5 + 1) * 5)
      : (above <= 20 ? above - 1 : ((above - 1) ~/ 5) * 5);
  return next * unit;
}

/// The time goal one step up or down from [time]: by 5 minutes up to an hour, by 15 beyond.
Duration stepGoalTime(Duration time, {required bool up}) {
  final now = time.inMinutes;
  final next = up
      ? (now < 60 ? (now ~/ 5 + 1) * 5 : (now ~/ 15 + 1) * 15)
      : (now <= 60 ? ((now - 1) ~/ 5) * 5 : ((now - 1) ~/ 15) * 15);
  return Duration(minutes: next);
}

/// A distance or a riding time to reach each day, with today's ring and this week's.
class DailyGoalScreen extends StatefulWidget {
  const DailyGoalScreen({super.key});

  @override
  State<DailyGoalScreen> createState() => _DailyGoalScreenState();
}

class _DailyGoalScreenState extends State<DailyGoalScreen> {
  DailyGoal? _goal;
  StreamSubscription<void>? _reached;
  Timer? _swellTimer;

  /// The ring swells once when the goal is reached.
  bool _swell = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final goal = AppScope.of(context).goal!; // The screen shows and edits this goal.
    if (identical(goal, _goal)) return;
    _goal = goal;
    unawaited(_reached?.cancel());
    _reached = goal.reached.listen((_) {
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact());
      setState(() => _swell = true);
      _swellTimer?.cancel();
      _swellTimer = Timer(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => _swell = false);
      });
    });
  }

  @override
  void dispose() {
    unawaited(_reached?.cancel());
    _swellTimer?.cancel();
    super.dispose();
  }

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static String _amount(double progress) => switch (progress) {
    >= 1 => 'full',
    <= 0 => 'none',
    _ => '${(progress * 100).round()} percent',
  };

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final goal = _goal!;
    return ListenableBuilder(
      listenable: Listenable.merge([goal, scope.settings]),
      builder: (context, _) {
        final oh = Oh.of(context);
        final metric = scope.settings.metric;
        final scale = screenScale(context);
        final byDistance = goal.kind == GoalKind.distance;
        final today = goal.today;
        final done = byDistance
            ? formatDistance(today.metres, metric: metric)
            : _ridden(today.seconds);
        final target = byDistance
            ? formatGoalDistance(goal.metres, metric: metric)
            : _timeGoal(goal.time);
        final targetText = '${target.value} ${target.unit}'.trim();

        // The week from Monday; the controller keeps the seven days that end today.
        final week = goal.week;
        final now = week.last.day;
        final progress = [
          for (var weekday = 1; weekday <= 7; weekday++)
            weekday > now.weekday ? 0.0 : week[6 - (now.weekday - weekday)].progress,
        ];

        final atLowest = byDistance
            ? goal.metres <= (metric ? 1000 : _metresPerMile) * 1.01
            : goal.time.inMinutes <= 5;
        final atHighest = byDistance ? goal.metres >= 499500 : goal.time.inMinutes >= 1440;
        void step(bool up) => byDistance
            ? goal.setMetres(stepGoalDistance(goal.metres, up: up, metric: metric))
            : goal.setTime(stepGoalTime(goal.time, up: up));

        return OhPage(
          scroll: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const OhBar(title: 'Daily goal'),
              const SizedBox(height: 24),
              Center(
                child: HaloSlot(
                  size: 300 * scale,
                  scene: _swell ? const HaloScene.arrived() : HaloScene.progress(goal.progress),
                  child: HaloFace(
                    size: 300 * scale,
                    child: SizedBox(
                      width: 300 * scale * 0.66,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: OhNumeral(
                          done.value,
                          unit: done.unit,
                          size: 96,
                          caption: 'of $targetText today',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Semantics(
                label:
                    'This week: ${[for (var i = 0; i < now.weekday; i++) '${_days[i]} ${_amount(progress[i])}'].join(', ')}',
                excludeSemantics: true,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < 7; i++)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          StaticHalo(size: 36, scene: HaloScene.progress(progress[i])),
                          const SizedBox(height: 6),
                          Text(
                            _letters[i],
                            style: i == now.weekday - 1
                                ? oh.caps.copyWith(color: oh.text, letterSpacing: 0)
                                : oh.small.copyWith(fontSize: 12, height: 16 / 12),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              OhSegments<GoalKind>(
                options: const {GoalKind.distance: 'Distance', GoalKind.time: 'Time'},
                value: goal.kind,
                onChanged: goal.setKind,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _StepButton(
                    up: false,
                    label: 'Lower the goal',
                    onTap: atLowest ? null : () => step(false),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text.rich(
                        TextSpan(
                          text: '${target.value} ',
                          style: oh.num(34).copyWith(height: 1.1, letterSpacing: 0),
                          children: [
                            TextSpan(
                              text: '${target.unit} a day'.trim(),
                              style: oh.num(18, color: oh.text2).copyWith(letterSpacing: 0),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StepButton(
                    up: true,
                    label: 'Raise the goal',
                    onTap: atHighest ? null : () => step(true),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Spacer(),
              OhRow.toggle(
                title: 'Fill the ring on the device',

                value: goal.enabled,
                onChanged: goal.setEnabled,
              ),
            ],
          ),
        );
      },
    );
  }

  /// Time ridden today: minutes, then hours and minutes.
  static Quantity _ridden(int seconds) =>
      formatTimeSpan(Duration(seconds: seconds), rounded: false);

  /// The time goal: "45 min", or "1 h 30" with no unit after it.
  static Quantity _timeGoal(Duration time) {
    final text = formatMinutes(time);
    return time.inMinutes < 60 ? Quantity(text.split(' ').first, 'min') : Quantity(text, '');
  }
}

/// A round 64 button with a plus or a minus.
class _StepButton extends StatelessWidget {
  const _StepButton({required this.up, required this.label, required this.onTap});

  final bool up;
  final String label;
  final VoidCallback? onTap;

  static const _minus = '<path d="M5 12h14"/>';

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap == null
            ? null
            : () {
                unawaited(HapticFeedback.selectionClick());
                onTap!();
              },
        child: Opacity(
          opacity: onTap == null ? 0.38 : 1,
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(shape: BoxShape.circle, color: oh.raised),
            child: Center(
              child: OhIcon(up ? OhIcons.plus : _minus, size: 26, stroke: 2, color: oh.text),
            ),
          ),
        ),
      ),
    );
  }
}
