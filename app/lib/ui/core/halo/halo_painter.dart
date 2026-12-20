/// Paints a [HaloFrame].
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'halo_animator.dart';
import 'halo_scene.dart';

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
