/// The numeral shown inside the halo.
library;

import 'package:flutter/material.dart';

import '../text/oh_text.dart';

/// The numeral inside the halo with the word under it.
class HaloNumeral extends StatelessWidget {
  const HaloNumeral(
    this.value, {
    super.key,
    this.unit,
    required this.size,
    required this.caption,
    this.captionColor,
  });

  final String value;
  final String? unit;
  final double size;
  final String caption;
  final Color? captionColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        OhNumeral(value, unit: unit, size: size),
        const SizedBox(height: 4),
        OhCaps(caption, color: captionColor),
      ],
    );
  }
}
