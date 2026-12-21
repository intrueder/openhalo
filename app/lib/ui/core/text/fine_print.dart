/// A line of small print.
library;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// A line of small print, usually centred at the bottom of a screen.
class FinePrint extends StatelessWidget {
  const FinePrint(this.text, {super.key, this.center = false, this.color});

  final String text;
  final bool center;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Text(
      text,
      textAlign: center ? TextAlign.center : TextAlign.start,
      style: oh.small.copyWith(height: 1.45, color: color ?? oh.text3),
    );
  }
}
