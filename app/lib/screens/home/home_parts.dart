import 'package:flutter/material.dart';

import '../../ui/tokens.dart';
import '../../ui/widgets.dart';

/// Icons of Home and Settings that [OhIcons] lacks.
abstract final class HomeIcons {
  static const play = '<path d="M8 5l11 7-11 7z"/>';
  static const logo = '<path d="M12 4l9 5-9 5-9-5z"/><path d="M3 14l9 5 9-5"/>';
}

/// Text styles that the screens use next to the tokens.
extension OhLead on Oh {
  /// Paragraph text of a screen: between the text and the muted text.
  Color get soft => Color.lerp(text, text2, 0.55)!;

  /// The paragraph under a title.
  TextStyle get lead => body.copyWith(color: soft);

  /// The large title of a step, such as "Tap your code".
  TextStyle headline(double size) =>
      title.copyWith(fontSize: size, height: 1.12, letterSpacing: -0.02 * size);
}

/// How far sizes shrink on a phone narrower than 412 dp, the width the layout is drawn for.
double screenScale(BuildContext context) =>
    (MediaQuery.sizeOf(context).width / 412).clamp(0.7, 1.0);

Future<void> Function()? _lastAttempt;

/// Runs a command for the device and remembers it, so that "Try again" on a refusal repeats it.
Future<void> attempt(Future<void> Function() action) {
  _lastAttempt = action;
  return action();
}

/// Repeats the command that [attempt] ran last.
Future<void> retryLastAttempt() async => _lastAttempt?.call();

/// The top of Home: the device's name, a status line, and the way into Settings.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.name,
    required this.status,
    required this.dot,
    this.glow = true,
    this.onSettings,
  });

  final String name;
  final String status;
  final Color dot;
  final bool glow;

  /// Null on a sheet, where the header only repeats what is behind it.
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    name,
                    style: oh.heading,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    OhDot(color: dot, glow: glow),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        status,
                        style: oh.small,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (onSettings != null)
            OhIconButton(OhIcons.settings, label: 'Settings', onTap: onSettings),
        ],
      ),
    );
  }
}

/// The numeral inside the halo with the word under it.
class HaloNumeral extends StatelessWidget {
  const HaloNumeral(
    this.value, {
    super.key,
    this.unit,
    required this.size,
    required this.caption,
    this.captionColor,
  });

  final String value;
  final String? unit;
  final double size;
  final String caption;
  final Color? captionColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        OhNumeral(value, unit: unit, size: size),
        const SizedBox(height: 4),
        OhCaps(caption, color: captionColor),
      ],
    );
  }
}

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

/// Two buttons side by side, as at the bottom of several screens.
class ButtonPair extends StatelessWidget {
  const ButtonPair(this.left, this.right, {super.key});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      const SizedBox(width: 8),
      Expanded(child: right),
    ],
  );
}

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
