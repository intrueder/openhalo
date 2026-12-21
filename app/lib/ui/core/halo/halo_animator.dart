/// The frame the painter draws, and the animator that moves it towards a scene.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'halo_scene.dart';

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
