import 'dart:async';

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'tokens.dart';

/// What the halo shows.
enum HaloKind {
  off,
  searching,
  connecting,
  idle,
  listening,
  light,
  arc,
  wrongWay,
  arrived,
  progress,
  call,
  rain,
  lowBattery,
  alarmArmed,
  alarmTriggered,
  refused,
  ignite,
  demo,
}

/// A state the halo should show. Screens describe it; [HaloStage] animates towards it.
@immutable
class HaloScene {
  const HaloScene(
    this.kind, {
    this.hue = HaloHue.beam,
    this.angle = 0,
    this.span = 3,
    this.progress = 0,
    this.blinking = false,
    this.pressed = false,
  });

  const HaloScene.off() : this(HaloKind.off);
  const HaloScene.idle() : this(HaloKind.idle);

  /// The comet that circles while the app looks for a device or for a new route.
  const HaloScene.searching() : this(HaloKind.searching);

  /// [progress] is 1/3 once the link is up, 2/3 after the key exchange, 1 when accepted.
  const HaloScene.connecting(double progress) : this(HaloKind.connecting, progress: progress);

  /// Rests dimly; flashes while [pressed], which follows the real tap on the device.
  const HaloScene.listening({bool pressed = false}) : this(HaloKind.listening, pressed: pressed);
  const HaloScene.light({bool blinking = false}) : this(HaloKind.light, blinking: blinking);

  /// A turn [distance] metres ahead, [angle] degrees clockwise from straight on. The arc grows
  /// from 3 to 11 lights over the last 300 metres.
  HaloScene.turn({required double angle, required double distance})
    : this(
        HaloKind.arc,
        hue: HaloHue.go,
        angle: angle,
        span: 3 + 8 * (1 - math.min(math.max(distance, 0), 300) / 300),
      );

  /// Two lights that point back to the route.
  const HaloScene.offRoute(double angle)
    : this(HaloKind.arc, hue: HaloHue.stray, angle: angle, span: 2);

  /// One light, shared with its neighbours, that points at the target.
  const HaloScene.compass(double angle) : this(HaloKind.arc, angle: angle, span: 1.5);
  const HaloScene.wrongWay() : this(HaloKind.wrongWay, hue: HaloHue.stray, angle: 180, span: 3);
  const HaloScene.arrived() : this(HaloKind.arrived, hue: HaloHue.go);

  /// A ring filled clockwise to [progress], 0 to 1: the daily goal, a step counter.
  const HaloScene.progress(double progress, {HaloHue hue = HaloHue.go})
    : this(HaloKind.progress, hue: hue, progress: progress);
  const HaloScene.call() : this(HaloKind.call, hue: HaloHue.call);
  const HaloScene.rain() : this(HaloKind.rain, hue: HaloHue.rain);
  const HaloScene.lowBattery() : this(HaloKind.lowBattery, hue: HaloHue.stray);
  const HaloScene.alarmArmed() : this(HaloKind.alarmArmed, hue: HaloHue.stop);
  const HaloScene.alarmTriggered() : this(HaloKind.alarmTriggered, hue: HaloHue.stop);
  const HaloScene.refused() : this(HaloKind.refused, hue: HaloHue.stop);

  /// The lights switch on one after another, then the ring swells: first pairing.
  const HaloScene.ignite() : this(HaloKind.ignite);

  /// Every other light at half: nothing real ever looks like this.
  const HaloScene.demo() : this(HaloKind.demo);

  final HaloKind kind;
  final HaloHue hue;

  /// Degrees clockwise from the top.
  final double angle;

  /// Width of an arc, in lights.
  final double span;
  final double progress;
  final bool blinking;
  final bool pressed;

  /// Whether the scene changes over time on its own.
  bool get animated => switch (kind) {
    HaloKind.searching ||
    HaloKind.idle ||
    HaloKind.wrongWay ||
    HaloKind.call ||
    HaloKind.rain ||
    HaloKind.lowBattery ||
    HaloKind.alarmTriggered => true,
    HaloKind.light => blinking,
    _ => false,
  };

  /// Seconds the displayed lights take to follow this scene: short where edges must be crisp.
  double get response => switch (kind) {
    HaloKind.searching || HaloKind.rain => 0.03,
    HaloKind.alarmTriggered || HaloKind.listening || HaloKind.ignite => 0.02,
    HaloKind.light => blinking ? 0.02 : 0.09,
    HaloKind.arc || HaloKind.progress || HaloKind.connecting => 0.14,
    _ => 0.11,
  };

  /// Words for a screen reader.
  String get label => switch (kind) {
    HaloKind.off => 'Halo, not connected',
    HaloKind.searching => 'Halo, searching',
    HaloKind.connecting => 'Halo, connecting',
    HaloKind.idle => 'Halo, connected',
    HaloKind.listening => 'Halo, listening for taps',
    HaloKind.light => 'Halo, front light on',
    HaloKind.arc => hue == HaloHue.stray ? 'Halo, off route' : 'Halo, direction',
    HaloKind.wrongWay => 'Halo, wrong way',
    HaloKind.arrived => 'Halo, arrived',
    HaloKind.progress => 'Halo, ${(progress * 100).round()} percent',
    HaloKind.call => 'Halo, incoming call',
    HaloKind.rain => 'Halo, rain ahead',
    HaloKind.lowBattery => 'Halo, low battery',
    HaloKind.alarmArmed => 'Halo, alarm armed',
    HaloKind.alarmTriggered => 'Halo, alarm',
    HaloKind.refused => 'Halo, command refused',
    HaloKind.ignite => 'Halo, paired',
    HaloKind.demo => 'Halo, demo',
  };

  static const lights = 24;

  /// Distance in lights between light [i] and [angle], the short way round.
  static double _d(int i, double angle) => ((i * 15 - angle + 540) % 360 - 180).abs() / 15;

  static double _arc(int i, double angle, double span) =>
      (span / 2 - _d(i, angle) + 0.5).clamp(0.0, 1.0);

  static double _wave(double t, double period) => 0.5 - 0.5 * math.cos(2 * math.pi * t / period);

  /// Intensity of light [i], 0 to 1, [t] seconds after the scene started. With [still], the
  /// reduced-motion set: nothing pulses or travels.
  double intensity(int i, double t, {bool still = false}) {
    switch (kind) {
      case HaloKind.off:
        return 0;
      case HaloKind.searching:
        final head = still ? 0.0 : lights * t / 2.2;
        final k = (head - i) % lights;
        final v = math.max(0.0, 1 - k / 9);
        return v * v * (still ? 0.4 + 0.6 * _wave(t, 2.2) : 1);
      case HaloKind.connecting:
      case HaloKind.progress:
        return (lights * progress - i).clamp(0.0, 1.0);
      case HaloKind.idle:
        return still ? 0.255 : 0.255 + 0.085 * math.sin(2 * math.pi * t / 4.8);
      case HaloKind.listening:
        return pressed ? 1 : 0.2;
      case HaloKind.light:
        if (!blinking) return 1;
        return (t % 1.0) < 0.5 ? 1 : 0.15;
      case HaloKind.arc:
        return _arc(i, angle, span);
      case HaloKind.wrongWay:
        return _arc(i, 180, 3) * (still ? 1 : 0.6 + 0.4 * math.cos(2 * math.pi * t / 1.2));
      case HaloKind.arrived:
        return 1;
      case HaloKind.call:
        return still ? 1 : 0.25 + 0.75 * _wave(t, 1.2);
      case HaloKind.rain:
        final k = (lights * t / 1.1 - i) % lights;
        final v = math.max(0.0, 1 - k / 9);
        return still ? 0.6 : v * v;
      case HaloKind.lowBattery:
        if (i >= 11 && i <= 13) return still ? 1 : 0.35 + 0.65 * _wave(t, 2.4);
        return still ? 0.255 : 0.255 + 0.085 * math.sin(2 * math.pi * t / 4.8);
      case HaloKind.alarmArmed:
        return t < 0.16 ? 1 : (i == 0 ? 1 : 0);
      case HaloKind.alarmTriggered:
        return (t % 0.35) < 0.175 ? 1 : 0.3;
      case HaloKind.refused:
        if (i != 23 && i > 1) return 0;
        return t < 0.64 && (t % 0.32) >= 0.16 ? 0 : 1;
      case HaloKind.ignite:
        return still ? 1 : ((t - i * 0.022) / 0.08).clamp(0.0, 1.0);
      case HaloKind.demo:
        return i.isEven ? 0.5 : 0;
    }
  }

  /// Opacity of the wash of light behind the halo.
  double flood(double t) => switch (kind) {
    HaloKind.off || HaloKind.demo => 0,
    HaloKind.idle || HaloKind.lowBattery => 0.07 + 0.02 * math.sin(2 * math.pi * t / 4.8),
    HaloKind.light || HaloKind.arrived || HaloKind.ignite => 0.26,
    HaloKind.arc => hue == HaloHue.go ? 0.08 + 0.12 * ((span - 3) / 8).clamp(0.0, 1.0) : 0.06,
    _ => 0.08,
  };

  /// Seconds after the start at which the ring swells once; null for no swell.
  double? get swellAt => switch (kind) {
    HaloKind.arrived => 0.45,
    HaloKind.ignite => 0.53,
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      other is HaloScene &&
      other.kind == kind &&
      other.hue == hue &&
      other.angle == angle &&
      other.span == span &&
      other.progress == progress &&
      other.blinking == blinking &&
      other.pressed == pressed;

  @override
  int get hashCode => Object.hash(kind, hue, angle, span, progress, blinking, pressed);
}

/// What the painter draws: 24 intensities, one colour, a flood level and a scale.
class HaloFrame extends ChangeNotifier {
  final intensities = Float32List(HaloScene.lights);
  Color color = Oh.dark.beam;
  Color ledOff = Oh.dark.ledOff;
  double flood = 0;
  double scale = 1;

  /// Opacity of the whole halo; 0 while no screen wants one.
  double alpha = 0;
  Rect rect = Rect.zero;

  /// Strength of the bloom around lit lights; lower on a light background.
  double bloom = 1;
  bool wide = false;

  void changed() => notifyListeners();
}

/// Draws a [HaloFrame]. The glow comes from two pre-blurred sprites, never from a blur per frame.
class HaloPainter extends CustomPainter {
  HaloPainter(this.frame) : super(repaint: frame);

  final HaloFrame frame;
  static final _sprites = <int, ({ui.Image core, ui.Image bloom, double extent})>{};

  /// Sprite pixels per logical pixel.
  static const _density = 2.0;

  static ({ui.Image core, ui.Image bloom, double extent}) _spritesFor(double size) {
    final key = (size / 4).round();
    return _sprites.putIfAbsent(key, () {
      final w = size * 0.07, h = size * 0.028;
      final extent = size * 0.36;
      ui.Image draw(double sigma) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)..scale(_density);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(extent / 2, extent / 2), width: w, height: h),
            Radius.circular(h / 2),
          ),
          Paint()
            ..color = Colors.white
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
        );
        final pixels = (extent * _density).ceil();
        return recorder.endRecording().toImageSync(pixels, pixels);
      }

      return (core: draw(size * 0.015), bloom: draw(size * 0.05), extent: extent);
    });
  }

  @override
  void paint(Canvas canvas, Size _) {
    final f = frame;
    if (f.alpha <= 0.01 || f.rect.width < 2) return;
    final size = f.rect.width * f.scale;
    final center = f.rect.center;
    final radius = size * 0.44;

    if (f.flood > 0.005) {
      final reach = size * 0.5 + size * 0.28;
      canvas.drawCircle(
        center,
        reach,
        Paint()
          ..shader = ui.Gradient.radial(
            center,
            reach,
            [f.color.withValues(alpha: f.flood * f.alpha), f.color.withValues(alpha: 0)],
            const [0, 0.62],
          ),
      );
    }
    if (f.wide) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = size * 0.3
          ..shader = ui.Gradient.radial(
            center,
            radius + size * 0.15,
            [
              f.color.withValues(alpha: 0),
              f.color.withValues(alpha: 0.2 * f.alpha * f.bloom),
              f.color.withValues(alpha: 0),
            ],
            [(radius - size * 0.15) / (radius + size * 0.15), radius / (radius + size * 0.15), 1],
          ),
      );
    }

    if (f.bloom > 0) {
      final sprites = _spritesFor(size);
      final spriteRect = Rect.fromLTWH(
        0,
        0,
        sprites.core.width.toDouble(),
        sprites.core.height.toDouble(),
      );
      final anchor = sprites.extent * _density / 2;
      final transforms = <RSTransform>[];
      final rects = <Rect>[];
      final core = <Color>[], bloom = <Color>[];
      for (var i = 0; i < HaloScene.lights; i++) {
        final level = f.intensities[i];
        if (level <= 0.02) continue;
        final a = i * math.pi / 12;
        transforms.add(
          RSTransform.fromComponents(
            rotation: a,
            scale: 1 / _density,
            anchorX: anchor,
            anchorY: anchor,
            translateX: center.dx + radius * math.sin(a),
            translateY: center.dy - radius * math.cos(a),
          ),
        );
        rects.add(spriteRect);
        core.add(f.color.withValues(alpha: 0.85 * level * f.alpha * f.bloom));
        bloom.add(f.color.withValues(alpha: 0.45 * level * f.alpha * f.bloom));
      }
      if (transforms.isNotEmpty) {
        final paint = Paint()..filterQuality = FilterQuality.low;
        canvas.drawAtlas(sprites.bloom, transforms, rects, bloom, BlendMode.modulate, null, paint);
        canvas.drawAtlas(sprites.core, transforms, rects, core, BlendMode.modulate, null, paint);
      }
    }

    final w = size * 0.07, h = size * 0.028;
    final shape = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w, height: h),
      Radius.circular(h / 2),
    );
    final paint = Paint();
    for (var i = 0; i < HaloScene.lights; i++) {
      final a = i * math.pi / 12;
      canvas
        ..save()
        ..translate(center.dx + radius * math.sin(a), center.dy - radius * math.cos(a))
        ..rotate(a);
      paint.color = Color.lerp(f.ledOff, f.color, f.intensities[i])!.withValues(alpha: f.alpha);
      canvas
        ..drawRRect(shape, paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(HaloPainter oldDelegate) => oldDelegate.frame != frame;
}

/// Moves a [HaloFrame] towards a [HaloScene] over time: cross-fades, colour changes through
/// unlit, the swell.
class HaloAnimator {
  HaloAnimator(this.frame);

  final HaloFrame frame;
  HaloScene _scene = const HaloScene.off();
  double _sceneTime = 0;
  HaloHue _hue = HaloHue.beam;
  double _swell = 0, _swellVelocity = 0;
  bool _swelled = false;

  /// Advances by [dt] seconds. Returns whether anything visible changed.
  bool step(HaloScene scene, double dt, Oh oh, {bool still = false, bool snap = false}) {
    if (scene.kind != _scene.kind || scene.hue != _scene.hue) {
      _sceneTime = 0;
      _swelled = false;
    }
    _scene = scene;
    _sceneTime += dt;

    // A change of colour goes through unlit, never through a mix of the two.
    var brightest = 0.0;
    for (final level in frame.intensities) {
      brightest = math.max(brightest, level);
    }
    final recolor = scene.hue != _hue && !snap;
    if (recolor && brightest < 0.05 || snap) _hue = scene.hue;
    final waitingForDark = scene.hue != _hue;

    final blend = snap ? 1.0 : 1 - math.exp(-dt / (waitingForDark ? 0.04 : scene.response));
    var moved = snap;
    for (var i = 0; i < HaloScene.lights; i++) {
      final target = waitingForDark ? 0.0 : scene.intensity(i, _sceneTime, still: still);
      final next = frame.intensities[i] + (target - frame.intensities[i]) * blend;
      if ((next - frame.intensities[i]).abs() > 0.002) moved = true;
      frame.intensities[i] = next;
    }

    final flood = waitingForDark ? 0.0 : scene.flood(still ? 0 : _sceneTime);
    final nextFlood = frame.flood + (flood - frame.flood) * blend;
    if ((nextFlood - frame.flood).abs() > 0.001) moved = true;
    frame.flood = nextFlood;

    final swellAt = scene.swellAt;
    if (swellAt != null && !_swelled && _sceneTime >= swellAt && !still) {
      _swelled = true;
      _swellVelocity = 1.1; // A push; the spring brings the ring back to rest.
    }
    if (_swell != 0 || _swellVelocity != 0) {
      const spring = Springs.swell;
      _swellVelocity += (-spring.stiffness * _swell - spring.damping * _swellVelocity) * dt;
      _swell += _swellVelocity * dt;
      if (_swell.abs() < 0.0005 && _swellVelocity.abs() < 0.005) _swell = _swellVelocity = 0;
      moved = true;
    }
    frame
      ..scale = 1 + _swell
      ..wide = (scene.kind == HaloKind.arrived || scene.kind == HaloKind.ignite)
      ..color = oh.hue(_hue)
      ..ledOff = oh.ledOff
      ..bloom = oh.light ? 0.35 : 1;
    return moved;
  }
}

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
