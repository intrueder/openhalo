/// The on and off switch.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';

/// The 72 by 44 switch. [color] is the track when on: the beam for the light, go elsewhere.
class OhSwitch extends StatelessWidget {
  const OhSwitch({super.key, required this.value, required this.onChanged, this.color});

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final on = color ?? oh.go;
    return Semantics(
      toggled: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null
            ? null
            : () {
                unawaited(HapticFeedback.selectionClick());
                onChanged!(!value);
              },
        child: Opacity(
          opacity: onChanged == null ? 0.38 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: 72,
            height: 44,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: value ? on : oh.raised,
              borderRadius: BorderRadius.circular(22),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: value ? oh.onLit : oh.text3,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
