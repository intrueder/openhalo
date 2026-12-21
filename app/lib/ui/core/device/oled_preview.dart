/// A preview of the device's 128 by 64 display, shared by the cards, home and settings screens.
library;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// A faithful preview of the device's one-colour 128 by 64 display. [painter] draws on a canvas
/// of exactly 128 by 64; [lines] is a shortcut for one or two lines of centred text.
class OledPreview extends StatelessWidget {
  const OledPreview({super.key, this.painter, this.lines = const [], this.width = 128});

  final void Function(Canvas canvas, Paint ink)? painter;
  final List<String> lines;

  /// Width on screen; the height is half of it.
  final double width;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: width,
        height: width / 2,
        color: const Color(0xFF000000),
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: 128,
            height: 64,
            child: CustomPaint(
              painter: painter == null ? null : _OledPainter(painter!),
              child: lines.isEmpty
                  ? null
                  : Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (i, line) in lines.indexed)
                            Text(
                              line,
                              maxLines: 1,
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(
                                fontFamily: Oh.numerals,
                                fontWeight: FontWeight.w600,
                                fontSize: i == 0 && lines.length > 1 ? 26 : 14,
                                height: 1.05,
                                color: const Color(0xFFEAF2FF),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OledPainter extends CustomPainter {
  _OledPainter(this.draw);
  final void Function(Canvas canvas, Paint ink) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(
    canvas,
    Paint()
      ..color = const Color(0xFFEAF2FF)
      ..isAntiAlias = false,
  );

  @override
  bool shouldRepaint(_OledPainter oldDelegate) => true;
}
