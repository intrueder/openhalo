import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../../../nav/format.dart';
import '../../../core/theme/tokens.dart';

/// The shape of a route as a small green line on a raised tile, for the list of routes.
class RouteThumbnail extends StatelessWidget {
  const RouteThumbnail(this.line, {super.key, this.size = 52});

  /// Null while the file is being read: the tile is empty.
  final List<GeoPoint>? line;
  final double size;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: oh.raised, borderRadius: BorderRadius.circular(16)),
        child: line == null
            ? null
            : RepaintBoundary(child: CustomPaint(painter: _LinePainter(line!, oh.go))),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.line, this.color);

  final List<GeoPoint> line;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (line.length < 2) return;
    // At this size a few dozen points draw any route.
    final step = math.max(1, line.length ~/ 80);
    final picked = [for (var i = 0; i < line.length; i += step) line[i], line.last];
    // A degree of longitude is shorter than one of latitude, the more so away from the equator.
    final squeeze = math.cos(picked.first.latitude * math.pi / 180);
    final xs = [for (final p in picked) p.longitude * squeeze],
        ys = [for (final p in picked) -p.latitude];
    final left = xs.reduce(math.min), top = ys.reduce(math.min);
    final width = xs.reduce(math.max) - left, height = ys.reduce(math.max) - top;
    final room = size.shortestSide - 20;
    final scale = room / math.max(math.max(width, height), 1e-9);
    final dx = (size.width - width * scale) / 2, dy = (size.height - height * scale) / 2;
    final path = Path();
    for (var i = 0; i < picked.length; i++) {
      final x = dx + (xs[i] - left) * scale, y = dy + (ys[i] - top) * scale;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) => !identical(old.line, line) || old.color != color;
}

/// The heights along a route: a green line over a faint fill, with the lowest start, the highest
/// point and the length written under it.
class ElevationChart extends StatelessWidget {
  const ElevationChart(this.profile, {super.key, required this.metric});

  final ElevationProfile profile;
  final bool metric;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final first = profile.samples.first, last = profile.samples.last, top = profile.highest;
    final figures = oh.num(
      15,
      weight: 500,
      color: oh.text2,
    ).copyWith(height: 1.3, letterSpacing: 0);
    final peak =
        '${formatHeight(top.elevation, metric: metric)} at ${formatDistance(top.distance, metric: metric)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          image: true,
          label:
              'Elevation profile: from ${formatHeight(first.elevation, metric: metric)}, highest $peak, '
              'ending at ${formatHeight(last.elevation, metric: metric)}',
          child: SizedBox(
            height: 150,
            child: RepaintBoundary(
              child: CustomPaint(painter: _ProfilePainter(profile.thinned(160), oh.go, oh.line)),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text(formatHeight(first.elevation, metric: metric).toString(), style: figures),
            Expanded(
              child: Text(peak, textAlign: TextAlign.center, style: figures),
            ),
            Text(formatDistance(last.distance, metric: metric).toString(), style: figures),
          ],
        ),
      ],
    );
  }
}

class _ProfilePainter extends CustomPainter {
  _ProfilePainter(this.profile, this.color, this.base);

  final ElevationProfile profile;
  final Color color;
  final Color base;

  @override
  void paint(Canvas canvas, Size size) {
    final samples = profile.samples;
    final length = math.max(samples.last.distance - samples.first.distance, 1.0);
    final low = profile.lowest.elevation;
    // A flat route is a flat line, not noise blown up to the full height.
    final range = math.max(profile.highest.elevation - low, 20.0);
    // The highest point 26 from the top, the lowest 22 above the base line.
    const top = 26.0, bottom = 22.0;
    final line = Path();
    for (final (i, s) in samples.indexed) {
      final x = (s.distance - samples.first.distance) / length * size.width;
      final y = size.height - bottom - (s.elevation - low) / range * (size.height - top - bottom);
      i == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    final fill = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.12));
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawLine(
      Offset(0, size.height - 0.5),
      Offset(size.width, size.height - 0.5),
      Paint()..color = base,
    );
  }

  @override
  bool shouldRepaint(_ProfilePainter old) => !identical(old.profile, profile) || old.color != color;
}
