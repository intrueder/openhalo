/// A choice of two or three pills.
library;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'pressable.dart';

/// Two or three pills of which one is chosen.
class OhSegments<T> extends StatelessWidget {
  const OhSegments({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.color,
  });

  final Map<T, String> options;
  final T value;
  final ValueChanged<T>? onChanged;

  /// Fill of the chosen pill; the text colour by default.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Row(
      children: [
        for (final (i, entry) in options.entries.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              selected: entry.key == value,
              child: Pressable(
                onTap: onChanged == null ? null : () => onChanged!(entry.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 56,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: entry.key == value ? (color ?? oh.text) : oh.raised,
                    borderRadius: BorderRadius.circular(Radii.card),
                  ),
                  child: Text(
                    entry.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: oh.button.copyWith(
                      color: entry.key == value
                          ? (color == null ? oh.voidColor : oh.onLit)
                          : oh.text,
                      fontWeight: entry.key == value ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
