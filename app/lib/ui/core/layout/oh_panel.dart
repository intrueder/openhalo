/// A rounded panel on the raised colour.
library;

import 'package:flutter/material.dart';

import '../controls/pressable.dart';
import '../theme/tokens.dart';

/// A rounded panel on the raised colour: a status line, a card.
class OhPanel extends StatelessWidget {
  const OhPanel({
    super.key,
    required this.child,
    this.radius = 36,
    this.padding,
    this.onTap,
    this.color,
  });
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final panel = Container(
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        color: color ?? Oh.of(context).raised,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
    return onTap == null ? panel : Pressable(onTap: onTap, child: panel);
  }
}
