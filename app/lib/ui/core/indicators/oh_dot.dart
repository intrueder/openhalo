/// A small dot that shows a state.
library;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// A small dot that shows a state: connected, watching.
class OhDot extends StatelessWidget {
  const OhDot({super.key, required this.color, this.size = 8, this.glow = true});
  final Color color;
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      boxShadow: glow && !Oh.of(context).light
          ? [BoxShadow(color: color, blurRadius: size)]
          : const [],
    ),
  );
}
