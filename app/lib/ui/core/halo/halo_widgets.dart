/// Halo widgets: [StaticHalo], [HaloStage] and [HaloSlot].
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/tokens.dart';
import 'halo_animator.dart';
import 'halo_painter.dart';
import 'halo_scene.dart';

/// A halo that stays where it is laid out and does not animate over time: for lists, galleries
/// and anywhere several halos show at once.
class StaticHalo extends StatelessWidget {
  const StaticHalo({super.key, required this.size, this.scene = const HaloScene.idle()});

  final double size;
  final HaloScene scene;

  @override
  Widget build(BuildContext context) {
    final frame = HaloFrame()
      ..rect = Rect.fromLTWH(0, 0, size, size)
      ..alpha = 1;
    HaloAnimator(frame).step(scene, 1, Oh.of(context), still: true, snap: true);
    frame.flood = 0;
    return Semantics(
      label: scene.label,
      child: RepaintBoundary(
        child: CustomPaint(size: Size.square(size), painter: HaloPainter(frame)),
      ),
    );
  }
}

/// Gives every [HaloSlot] below it a live, animated halo. Without a stage above, as in a widget
/// test of one screen, a slot draws a [StaticHalo].
class HaloStage extends StatelessWidget {
  const HaloStage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => _HaloStageScope(child: child);
}

class _HaloStageScope extends InheritedWidget {
  const _HaloStageScope({required super.child});

  @override
  bool updateShouldNotify(_HaloStageScope oldWidget) => false;
}

/// A halo in its place on the page, in the state a screen wants. Its lights are painted with the
/// page, so they slide, scroll and dim with it. [child] is laid out inside the ring: a numeral,
/// an arrow.
class HaloSlot extends StatefulWidget {
  const HaloSlot({super.key, required this.size, this.scene = const HaloScene.idle(), this.child});

  final double size;
  final HaloScene scene;
  final Widget? child;

  @override
  State<HaloSlot> createState() => _HaloSlotState();
}

class _HaloSlotState extends State<HaloSlot>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _frame = HaloFrame()..alpha = 1;
  late final _animator = HaloAnimator(_frame);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _sinceIdlePaint = 0;
  bool _still = false, _live = false, _first = true;
  Oh _oh = Oh.dark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = context.dependOnInheritedWidgetOfExactType<_HaloStageScope>();
    _live = scope != null;
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _oh = Oh.of(context);
    if (_live && !_ticker.isActive) unawaited(_ticker.start());
    if (!_live && _ticker.isActive) _ticker.stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Idle must not cost battery: nothing animates while the app is not in front. A route that is
    // covered by another stops its tickers by itself (TickerMode).
    if (!_live) return;
    if (state == AppLifecycleState.resumed) {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        unawaited(_ticker.start());
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    final dt = _last == Duration.zero
        ? 0.016
        : math.min((elapsed - _last).inMicroseconds / 1e6, 0.05);
    _last = elapsed;
    final scene = widget.scene;
    // The first frame starts from the scene itself, so a page arrives with its halo already lit.
    final changed = _animator.step(scene, dt, _oh, still: _still, snap: _first);
    _first = false;
    // Slow scenes paint at 30 frames a second.
    _sinceIdlePaint += dt;
    final slow =
        _frame.scale == 1 && (scene.kind == HaloKind.idle || scene.kind == HaloKind.lowBattery);
    if (slow && _sinceIdlePaint < 1 / 30 - 0.002) return;
    if (changed) {
      _sinceIdlePaint = 0;
      _frame.changed();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    _frame.rect = Rect.fromLTWH(0, 0, size, size);
    return Semantics(
      label: widget.scene.label,
      liveRegion: true,
      child: SizedBox.square(
        dimension: size,
        child: _live
            ? RepaintBoundary(
                child: CustomPaint(
                  foregroundPainter: HaloPainter(_frame),
                  child: Center(child: widget.child),
                ),
              )
            : Stack(
                alignment: Alignment.center,
                children: [
                  StaticHalo(size: size, scene: widget.scene),
                  if (widget.child != null) widget.child!,
                ],
              ),
      ),
    );
  }
}
