/// What the halo shows: [HaloKind] and [HaloScene], the model and the maths of each light.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../theme/tokens.dart';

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
