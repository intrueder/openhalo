/// The face behind what a screen shows inside the halo.
library;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// What goes inside the halo of Home and of its sheets. In the light theme the ring sits on a
/// white disc.
class HaloFace extends StatelessWidget {
  const HaloFace({super.key, required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Stack(
      alignment: Alignment.center,
      children: [
        if (oh.light)
          Container(
            width: size * 0.825,
            height: size * 0.825,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: oh.surface,
              boxShadow: [
                BoxShadow(
                  color: oh.beam.withValues(alpha: 0.14),
                  blurRadius: 40,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
          ),
        child,
      ],
    );
  }
}
