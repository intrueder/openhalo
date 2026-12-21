/// The marks of a tap pattern. Device-specific; moves to its feature later.
library;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// The marks of a tap pattern: a dot for a short tap, a bar for a long one. Empty slots up to
/// [slots] are drawn unlit.
class TapMarks extends StatelessWidget {
  const TapMarks(this.pattern, {super.key, this.slots = 0, this.height = 12, this.color});

  /// Letters s and l, in either case.
  final String pattern;
  final int slots;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final taps = pattern.toLowerCase().split('').where((c) => c == 's' || c == 'l').toList();
    final count = taps.length > slots ? taps.length : slots;
    return Semantics(
      label: taps.isEmpty ? 'No taps yet' : taps.map((t) => t == 'l' ? 'long' : 'short').join(', '),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) SizedBox(width: height * 0.6),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: i < taps.length && taps[i] == 'l' ? height * 2.6 : height,
              height: height,
              decoration: BoxDecoration(
                color: i < taps.length ? (color ?? oh.text) : oh.ledOff,
                borderRadius: BorderRadius.circular(height / 2),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
