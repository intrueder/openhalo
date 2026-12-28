/// The bar-shaped slider.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';

class _AdjustSliderIntent extends Intent {
  const _AdjustSliderIntent(this.delta);
  final double delta;
}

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
    final step = (max - min) / 10;
    final increased = (value + step).clamp(min, max);
    final decreased = (value - step).clamp(min, max);
    String fmt(double v) => format?.call(v) ?? '${v.round()}';
    void stepTo(double next) {
      if (next == value) return;
      onChanged(next);
      onChangeEnd?.call(next);
    }

    return Semantics(
      slider: true,
      label: label,
      value: fmt(value),
      increasedValue: fmt(increased),
      decreasedValue: fmt(decreased),
      onIncrease: value < max ? () => stepTo(increased) : null,
      onDecrease: value > min ? () => stepTo(decreased) : null,
      // The width is read when a finger moves, not with a LayoutBuilder: a page that scrolls
      // measures its content, and a LayoutBuilder cannot be measured.
      child: FocusableActionDetector(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.arrowRight): _AdjustSliderIntent(1),
          SingleActivator(LogicalKeyboardKey.arrowUp): _AdjustSliderIntent(1),
          SingleActivator(LogicalKeyboardKey.arrowLeft): _AdjustSliderIntent(-1),
          SingleActivator(LogicalKeyboardKey.arrowDown): _AdjustSliderIntent(-1),
        },
        actions: <Type, Action<Intent>>{
          _AdjustSliderIntent: CallbackAction<_AdjustSliderIntent>(
            onInvoke: (intent) {
              stepTo((value + intent.delta * step).clamp(min, max));
              return null;
            },
          ),
        },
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
              child: ExcludeSemantics(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 60),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: oh.raised,
                    borderRadius: BorderRadius.circular(Radii.field),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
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
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        child: Row(
                          children: [
                            Expanded(child: Text(label, style: oh.button)),
                            Text(
                              fmt(value),
                              style: oh.num(22).copyWith(height: 1, letterSpacing: 0),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
