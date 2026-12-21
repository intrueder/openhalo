/// The bar-shaped slider.
library;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// The 60-high slider that fills like a bar, with its label and value inside.
class OhSlider extends StatelessWidget {
  const OhSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.onChangeEnd,
    this.format,
    this.color,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;
  final String Function(double)? format;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final c = color ?? oh.beam;
    final fraction = ((value - min) / (max - min)).clamp(0.0, 1.0);
    return Semantics(
      slider: true,
      label: label,
      value: format?.call(value) ?? '${value.round()}',
      // The width is read when a finger moves, not with a LayoutBuilder: a page that scrolls
      // measures its content, and a LayoutBuilder cannot be measured.
      child: Builder(
        builder: (context) {
          double at(double dx) => min + (dx / context.size!.width).clamp(0.0, 1.0) * (max - min);
          void set(double dx) => onChanged(at(dx));
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (d) => set(d.localPosition.dx),
            onHorizontalDragEnd: (_) => onChangeEnd?.call(value),
            onTapUp: (d) {
              set(d.localPosition.dx);
              onChangeEnd?.call(at(d.localPosition.dx));
            },
            child: Container(
              height: 60,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: oh.raised,
                borderRadius: BorderRadius.circular(Radii.field),
              ),
              child: Stack(
                children: [
                  FractionallySizedBox(
                    widthFactor: fraction,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(Radii.field),
                        gradient: LinearGradient(
                          colors: [c.withValues(alpha: 0.25), c.withValues(alpha: 0.75)],
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Row(
                        children: [
                          Expanded(child: Text(label, style: oh.button)),
                          Text(
                            format?.call(value) ?? '${value.round()}',
                            style: oh.num(22).copyWith(height: 1, letterSpacing: 0),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
