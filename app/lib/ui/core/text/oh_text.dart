/// Text pieces: the capitals heading and the numeral with its unit.
library;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// A section heading in capitals.
class OhCaps extends StatelessWidget {
  const OhCaps(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), style: Oh.of(context).caps.copyWith(color: color));
}

/// A numeral with its unit at 35% of the size, as inside the halo: "82 %".
class OhNumeral extends StatelessWidget {
  const OhNumeral(this.value, {super.key, this.unit, this.size = 104, this.caption, this.color});

  final String value;
  final String? unit;
  final double size;

  /// The word under the numeral, in capitals.
  final String? caption;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            text: value,
            style: oh.num(size, color: color),
            children: [
              if (unit != null)
                TextSpan(
                  text: ' $unit',
                  style: oh.num(size * 0.35, color: oh.text2).copyWith(letterSpacing: 0),
                ),
            ],
          ),
          maxLines: 1,
          softWrap: false,
          textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
        ),
        if (caption != null) ...[const SizedBox(height: 4), OhCaps(caption!)],
      ],
    );
  }
}
