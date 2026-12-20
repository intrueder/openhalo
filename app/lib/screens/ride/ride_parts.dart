import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';

/// Heavy shapes of the ride screen that [OhIcons] lacks: a 100 grid, 12 stroke.
abstract final class RideIcons {
  static const gps =
      '<circle cx="50" cy="50" r="12"/><path d="M50 12v14M50 74v14M12 50h14M74 50h14"/>';
  static const reroute = '<path d="M80 50a30 30 0 11-10-22M82 14v16H66"/>';
  static const arrived = '<path d="M22 52l20 20 38-42"/>';
}

/// Instrument Sans at a size and weight the tokens have no name for. The typeface is a variable
/// font, so the axis is set along with the weight.
TextStyle rideSans(
  Oh oh,
  double size,
  int weight, {
  double height = 1.2,
  Color? color,
  double spacing = 0,
}) => oh.body.copyWith(
  fontSize: size,
  height: height,
  fontWeight: FontWeight.values[weight ~/ 100 - 1],
  fontVariations: [FontVariation('wght', weight.toDouble())],
  letterSpacing: spacing * size,
  color: color ?? oh.text,
);

/// How a turn of [angle] degrees (positive is right) is drawn, said, and shown on the ring.
({String icon, String phrase, double ring}) turnShape(int angle) {
  final sharpness = angle.abs();
  final right = angle > 0;
  if (sharpness < 20) return (icon: OhIcons.turnStraight, phrase: 'Keep straight', ring: 0);
  if (sharpness < 60) {
    return right
        ? (icon: OhIcons.turnSlightRight, phrase: 'Bear right', ring: 45)
        : (icon: OhIcons.turnSlightLeft, phrase: 'Bear left', ring: 315);
  }
  if (sharpness <= 150) {
    return right
        ? (icon: OhIcons.turnRight, phrase: 'Turn right', ring: 90)
        : (icon: OhIcons.turnLeft, phrase: 'Turn left', ring: 270);
  }
  return (icon: OhIcons.turnAround, phrase: 'Turn around', ring: 180);
}

/// The pill at the bottom of the riding screen: 88 high, so a gloved thumb finds it.
class RidePill extends StatefulWidget {
  const RidePill(
    this.label, {
    super.key,
    required this.onTap,
    this.primary = false,
    this.strong = true,
    this.minWidth = 0,
    this.fontSize = 18,
    this.inset = 28,
  });

  final String label;
  final VoidCallback onTap;

  /// Filled with the text colour: the one action the screen asks for.
  final bool primary;
  final bool strong;
  final double minWidth;
  final double fontSize;

  /// Space left and right of the label.
  final double inset;

  @override
  State<RidePill> createState() => _RidePillState();
}

class _RidePillState extends State<RidePill> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: () {
          unawaited(HapticFeedback.selectionClick());
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: widget.primary ? oh.text : oh.raised,
              borderRadius: BorderRadius.circular(44),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: 88, minWidth: widget.minWidth),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: widget.inset, vertical: 8),
                  child: Text(
                    widget.label,
                    textAlign: TextAlign.center,
                    style: rideSans(
                      oh,
                      widget.fontSize,
                      widget.strong ? 600 : 500,
                      color: widget.primary ? oh.voidColor : oh.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A notice above the halo that does not take the turn away: rain ahead, the device out of reach.
class RideBanner extends StatelessWidget {
  const RideBanner({
    super.key,
    required this.icon,
    required this.color,
    required this.text,
    this.iconSize = 24,
  });

  final String icon;
  final Color color;
  final InlineSpan text;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        decoration: BoxDecoration(
          color: oh.raised,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: color, width: 2),
        ),
        child: Row(
          children: [
            OhIcon(icon, size: iconSize, stroke: 2, color: color),
            const SizedBox(width: 12),
            Expanded(child: Text.rich(text)),
          ],
        ),
      ),
    );
  }
}

/// A distance in the numeral face with its unit a third as large, or a word such as "Arrived".
/// It shrinks to the width it is given and follows the system text size only up to 1.3.
class RideNumeral extends StatelessWidget {
  const RideNumeral(
    this.value, {
    super.key,
    this.unit,
    required this.size,
    this.gap = 8,
    this.height = 0.92,
  });

  final String value;
  final String? unit;
  final double size;

  /// Between the value and its unit.
  final double gap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text.rich(
        TextSpan(
          text: value,
          style: oh.num(size).copyWith(height: height),
          children: [
            if (unit != null) ...[
              WidgetSpan(child: SizedBox(width: gap)),
              TextSpan(
                text: unit,
                style: oh.num(size / 3, color: oh.text2).copyWith(letterSpacing: 0),
              ),
            ],
          ],
        ),
        maxLines: 1,
        softWrap: false,
        textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
      ),
    );
  }
}

/// A figure of a ride with its unit and what it is: "19.5 km/h, Average speed".
class RideStat extends StatelessWidget {
  const RideStat(this.value, this.name, {super.key, this.unit = ''});

  final String value;
  final String unit;
  final String name;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      label: '$name: $value $unit',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(
              text: value,
              style: oh.num(34).copyWith(height: 1, letterSpacing: 0),
              children: [
                if (unit.isNotEmpty)
                  TextSpan(
                    text: ' $unit',
                    style: oh.num(16, color: oh.text2).copyWith(letterSpacing: 0),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(name, style: oh.small),
        ],
      ),
    );
  }
}

/// The line next to the button: figures at 26 in the numeral face, the words between them small.
class RideFigures extends StatelessWidget {
  const RideFigures(this.parts, {super.key});

  /// Figures and words in turn, starting with a figure: `['3.1 km', ' left · ', '12 min']`.
  final List<String> parts;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final figure = oh.num(26, weight: 500).copyWith(height: 1.15, letterSpacing: 0);
    return Text.rich(
      TextSpan(
        style: figure,
        children: [
          for (final (i, part) in parts.indexed)
            TextSpan(
              text: part,
              style: i.isOdd ? figure.copyWith(fontSize: 16, color: oh.text2) : null,
            ),
        ],
      ),
    );
  }
}

/// Turns [child] to [degrees] clockwise, the short way round from where it was.
class Turned extends StatefulWidget {
  const Turned({super.key, required this.degrees, required this.child});

  final double degrees;
  final Widget child;

  @override
  State<Turned> createState() => _TurnedState();
}

class _TurnedState extends State<Turned> {
  late double _turns = widget.degrees / 360;

  @override
  void didUpdateWidget(Turned oldWidget) {
    super.didUpdateWidget(oldWidget);
    _turns += Geo.turn(oldWidget.degrees, widget.degrees) / 360;
  }

  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: _turns,
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300),
    curve: Curves.easeOutCubic,
    child: widget.child,
  );
}
