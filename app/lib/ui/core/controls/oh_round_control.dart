/// The round control with a label under it.
library;

import 'package:flutter/material.dart';

import '../icons/oh_icons.dart';
import '../theme/tokens.dart';
import 'pressable.dart';

/// A round control with a label under it: 64 on Home. [lit] fills it with the beam and a glow;
/// [ring] outlines it, as for an armed alarm.
class OhRoundControl extends StatelessWidget {
  const OhRoundControl({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.lit = false,
    this.toggled,
    this.ring,
    this.size = 64,
  });

  final String icon;
  final String label;
  final VoidCallback? onTap;
  final bool lit;
  final bool? toggled;
  final Color? ring;
  final double size;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      toggled: toggled ?? (lit || ring != null ? true : null),
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? 0.38 : 1,
          child: SizedBox(
            width: size,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: lit ? oh.beam : oh.raised,
                    border: ring == null ? null : Border.all(color: ring!, width: 2),
                    boxShadow: lit && !oh.light
                        ? [BoxShadow(color: oh.beam.withValues(alpha: 0.55), blurRadius: 28)]
                        : const [],
                  ),
                  child: Center(child: OhIcon(icon, size: 26, color: lit ? oh.onLit : oh.text)),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  style: oh.label.copyWith(fontSize: 12, fontWeight: FontWeight.w400),
                  maxLines: 1,
                  overflow: TextOverflow.visible,
                  softWrap: false,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
