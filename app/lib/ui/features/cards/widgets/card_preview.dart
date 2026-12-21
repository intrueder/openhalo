import 'package:flutter/widgets.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../../core/design_system.dart';
import '../../../core/theme/tokens.dart';

/// What a card of the ring looks like, with sample figures in the rider's units.
class CardSample {
  const CardSample(this.large, {this.small = const [], this.bar});

  /// The figure, in double-size pixels; null for a card of small lines only.
  final String? large;
  final List<String> small;

  /// A level under the figure, 0 to 1: the battery.
  final double? bar;

  /// Read out in place of the drawing.
  String get spoken => [?large, ...small].join(' ');

  static CardSample of(HaloCard card, {required bool metric, required bool is24h}) =>
      switch (card) {
        HaloCard.clock => CardSample(is24h ? '18:42' : '6:42'),
        HaloCard.battery => const CardSample('82%', bar: 0.82),
        HaloCard.speed =>
          metric ? const CardSample('24', small: ['KM/H']) : const CardSample('15', small: ['MPH']),
        HaloCard.distance =>
          metric ? const CardSample('12.4', small: ['KM']) : const CardSample('7.7', small: ['MI']),
        HaloCard.time => const CardSample('0:38'),
        HaloCard.averageSpeed =>
          metric
              ? const CardSample('21.6', small: ['AVG KM/H'])
              : const CardSample('13.4', small: ['AVG MPH']),
        HaloCard.navigation => CardSample(null, small: [metric ? '80 M' : '260 FT', 'RUE RACHEL']),
        HaloCard.goal => const CardSample('64%', small: ['GOAL']),
        HaloCard.calories || HaloCard.co2 => const CardSample(null),
      };
}

/// The 96 by 48 picture of a card in a row of the Ring cards screen, drawn on the display's own
/// 128 by 64 grid.
class CardPreview extends StatelessWidget {
  const CardPreview({super.key, required this.name, required this.sample});

  final String name;
  final CardSample sample;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      image: true,
      label: '$name card preview: ${sample.spoken}',
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        // The display is black in both themes; the hairline keeps it apart from a dark page.
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Oh.dark.line),
        ),
        child: OledPreview(width: 96, painter: _paint),
      ),
    );
  }

  void _paint(Canvas canvas, Paint ink) {
    // At 96 wide a dot of the display is three quarters of a pixel of the layout: without
    // smoothing some dots would come out twice as wide as their neighbours.
    ink.isAntiAlias = true;
    const gap = 3.0;
    final large = sample.large;
    final heights = [
      if (large != null) _glyphHeight * 2.0,
      if (sample.bar != null) 7.0,
      for (final _ in sample.small) _glyphHeight * 1.0,
    ];
    var y = ((64 - heights.fold(0.0, (sum, h) => sum + h) - gap * (heights.length - 1)) / 2)
        .floorToDouble();
    if (large != null) {
      _drawText(canvas, ink, large, y, 2);
      y += _glyphHeight * 2 + gap;
    }
    if (sample.bar case final level?) {
      const width = 80.0, left = (128 - width) / 2;
      canvas
        ..drawRect(Rect.fromLTWH(left, y, width, 1), ink)
        ..drawRect(Rect.fromLTWH(left, y + 6, width, 1), ink)
        ..drawRect(Rect.fromLTWH(left, y, 1, 7), ink)
        ..drawRect(Rect.fromLTWH(left + width - 1, y, 1, 7), ink)
        ..drawRect(Rect.fromLTWH(left, y, (width * level).roundToDouble(), 7), ink);
      y += 7 + gap;
    }
    for (final line in sample.small) {
      _drawText(canvas, ink, line, y, 1);
      y += _glyphHeight + gap;
    }
  }
}

const _glyphWidth = 5, _glyphHeight = 7;

/// A 5 by 7 dot-matrix face for the characters the samples use: one number per row, the left
/// dot in bit 4.
const _glyphs = <String, List<int>>{
  '0': [0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E],
  '1': [0x04, 0x0C, 0x04, 0x04, 0x04, 0x04, 0x0E],
  '2': [0x0E, 0x11, 0x01, 0x02, 0x04, 0x08, 0x1F],
  '3': [0x1F, 0x02, 0x04, 0x02, 0x01, 0x11, 0x0E],
  '4': [0x02, 0x06, 0x0A, 0x12, 0x1F, 0x02, 0x02],
  '5': [0x1F, 0x10, 0x1E, 0x01, 0x01, 0x11, 0x0E],
  '6': [0x06, 0x08, 0x10, 0x1E, 0x11, 0x11, 0x0E],
  '7': [0x1F, 0x01, 0x02, 0x04, 0x08, 0x08, 0x08],
  '8': [0x0E, 0x11, 0x11, 0x0E, 0x11, 0x11, 0x0E],
  '9': [0x0E, 0x11, 0x11, 0x0F, 0x01, 0x02, 0x0C],
  'A': [0x0E, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11],
  'C': [0x0E, 0x11, 0x10, 0x10, 0x10, 0x11, 0x0E],
  'E': [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x1F],
  'F': [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x10],
  'G': [0x0E, 0x11, 0x10, 0x17, 0x11, 0x11, 0x0F],
  'H': [0x11, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11],
  'I': [0x0E, 0x04, 0x04, 0x04, 0x04, 0x04, 0x0E],
  'K': [0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11],
  'L': [0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x1F],
  'M': [0x11, 0x1B, 0x15, 0x15, 0x11, 0x11, 0x11],
  'O': [0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E],
  'P': [0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10, 0x10],
  'R': [0x1E, 0x11, 0x11, 0x1E, 0x14, 0x12, 0x11],
  'T': [0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04],
  'U': [0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E],
  'V': [0x11, 0x11, 0x11, 0x11, 0x11, 0x0A, 0x04],
  ':': [0x00, 0x04, 0x00, 0x00, 0x00, 0x04, 0x00],
  '.': [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x04],
  '%': [0x19, 0x1A, 0x02, 0x04, 0x08, 0x0B, 0x13],
  '/': [0x01, 0x02, 0x02, 0x04, 0x08, 0x08, 0x10],
};

/// Draws [text] centred on the 128-wide display with its top at [y], each dot [scale] pixels.
void _drawText(Canvas canvas, Paint ink, String text, double y, int scale) {
  final advance = (_glyphWidth + 1) * scale;
  var x = ((128 - (text.length * advance - scale)) / 2).floorToDouble();
  for (final char in text.split('')) {
    final rows = _glyphs[char];
    if (rows != null) {
      for (var row = 0; row < _glyphHeight; row++) {
        for (var column = 0; column < _glyphWidth; column++) {
          if (rows[row] & (0x10 >> column) == 0) continue;
          canvas.drawRect(
            Rect.fromLTWH(x + column * scale, y + row * scale, scale * 1.0, scale * 1.0),
            ink,
          );
        }
      }
    }
    x += advance;
  }
}
