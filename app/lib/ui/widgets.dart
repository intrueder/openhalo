import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'tokens.dart';

/// Line icons of the app: a 24 grid, 1.75 stroke, round caps and joins, never filled. Each
/// constant is the inside of an `<svg>` element.
abstract final class OhIcons {
  static const settings =
      '<path d="M4 7h10M18 7h2M4 17h2M10 17h10"/><circle cx="16" cy="7" r="2"/><circle cx="8" cy="17" r="2"/>';
  static const back = '<path d="M15 5l-7 7 7 7"/>';
  static const chevron = '<path d="M9 5l7 7-7 7"/>';
  static const close = '<path d="M6 6l12 12M18 6L6 18"/>';
  static const check = '<path d="M5 12.5l4.5 4.5L19 7.5"/>';
  static const light =
      '<circle cx="9" cy="12" r="4"/><path d="M16 12h5M15.5 7.5l4-2.5M15.5 16.5l4 2.5"/>';
  static const shield = '<path d="M12 3l7 3v5c0 4.5-3 8-7 10-4-2-7-5.5-7-10V6z"/>';
  static const horn = '<path d="M4 10v4h3l6 4V6l-6 4z"/><path d="M17 9a4 4 0 010 6"/>';
  static const bell =
      '<path d="M6 16v-5a6 6 0 0112 0v5l1.5 2h-15z"/><path d="M10 20.5a2 2 0 004 0"/>';
  static const text = '<rect x="3" y="7" width="18" height="10" rx="2"/><path d="M7 12h7"/>';
  static const pin =
      '<path d="M12 21s-6.5-5.6-6.5-10.5a6.5 6.5 0 0113 0C18.5 15.4 12 21 12 21z"/><circle cx="12" cy="10.5" r="2.2"/>';
  static const search = '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4.5 4.5"/>';
  static const battery = '<rect x="3" y="8" width="16" height="8" rx="2"/><path d="M21.5 11v2"/>';
  static const plug = '<path d="M9 3v5M15 3v5M6 8h12v4a6 6 0 01-12 0zM12 18v3"/>';
  static const clock = '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>';
  static const phone =
      '<path d="M6 3h3l1.5 4.5-2 1.5a12 12 0 006.5 6.5l1.500-2L21 15v3a3 3 0 01-3 3A15 15 0 013 6a3 3 0 013-3z"/>';
  static const rain =
      '<path d="M7 15a4 4 0 010-8 5.5 5.5 0 0110.5 1.500A3.300 3.300 0 0117 15z"/><path d="M9 18l-1 2.500M13 18l-1 2.500M17 18l-1 2.500"/>';
  static const map = '<path d="M9 5l-6 2v12l6-2 6 2 6-2V5l-6 2z"/><path d="M9 5v12M15 7v12"/>';
  static const compass = '<circle cx="12" cy="12" r="8.5"/><path d="M15.500 8.500l-2 5-5 2 2-5z"/>';
  static const route =
      '<circle cx="6" cy="18" r="2"/><circle cx="18" cy="6" r="2"/><path d="M8 18h6a3 3 0 000-6h-4a3 3 0 010-6h6"/>';
  static const share = '<path d="M12 15V4M8 8l4-4 4 4M5 13v5a2 2 0 002 2h10a2 2 0 002-2v-5"/>';
  static const copy =
      '<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V6a2 2 0 00-2-2H6a2 2 0 00-2 2v8a2 2 0 002 2h2"/>';
  static const eye =
      '<path d="M2.500 12S6 5.500 12 5.500 21.500 12 21.500 12 18 18.500 12 18.500 2.500 12 2.500 12z"/><circle cx="12" cy="12" r="2.800"/>';
  static const bluetooth = '<path d="M7 7.500l10 9-5 4v-17l5 4-10 9"/>';
  static const location = '<path d="M20 4L4 10.500l6.500 3L13.500 20z"/>';
  static const plus = '<path d="M12 5v14M5 12h14"/>';
  static const trash = '<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/>';
  static const power = '<path d="M12 3v9"/><path d="M6.500 6.500a8 8 0 1011 0"/>';
  static const warning = '<path d="M12 4l9.500 16h-19z"/><path d="M12 10v4.500M12 17.500v.01"/>';
  static const stop = '<rect x="6" y="6" width="12" height="12" rx="2"/>';
  static const north = '<path d="M12 3l5 16-5-3.500L7 19z"/>';
  static const file = '<path d="M7 3h7l4 4v14H7z"/><path d="M14 3v4h4"/>';

  /// Heavy turn shapes of the riding screen, on a 100 grid with a 12 stroke.
  static const turnStraight = '<path d="M50 84V20M24 44l26-26 26 26"/>';
  static const turnRight = '<path d="M28 84V50a14 14 0 0114-14h36M58 14l22 22-22 22"/>';
  static const turnLeft = '<path d="M72 84V50a14 14 0 00-14-14H22M42 14L20 36l22 22"/>';
  static const turnSlightRight = '<path d="M36 84V58L70 24M40 22h32v32"/>';
  static const turnSlightLeft = '<path d="M64 84V58L30 24M60 22H28v32"/>';
  static const turnAround = '<path d="M30 84V40a20 20 0 0140 0v38M52 60l18 20 18-20"/>';
  static const flag = '<path d="M28 88V14M28 18h44l-10 16 10 16H28"/>';
}

String _hex(Color c) => '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';

/// One of [OhIcons], or any inner SVG markup in the same style.
class OhIcon extends StatelessWidget {
  const OhIcon(
    this.markup, {
    super.key,
    this.size = 24,
    this.color,
    this.stroke = 1.75,
    this.grid = 24,
    this.label,
  });

  /// A heavy turn shape from the 100 grid.
  const OhIcon.turn(this.markup, {super.key, this.size = 160, this.color, this.label})
    : stroke = 12,
      grid = 100;

  final String markup;
  final double size;
  final Color? color;
  final double stroke;
  final int grid;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? Oh.of(context).text;
    return SvgPicture.string(
      '<svg viewBox="0 0 $grid $grid" fill="none" stroke="${_hex(c)}" stroke-opacity="${c.a.toStringAsFixed(3)}" '
      'stroke-width="$stroke" stroke-linecap="round" stroke-linejoin="round">$markup</svg>',
      width: size,
      height: size,
      semanticsLabel: label,
      excludeFromSemantics: label == null,
    );
  }
}

/// A page: the void background, safe area, the screen margin of 24 and 28 at the top and bottom.
class OhPage extends StatelessWidget {
  const OhPage({super.key, required this.child, this.padded = true, this.scroll = false});

  final Widget child;
  final bool padded;

  /// Wraps [child] so that it scrolls when the text scale or a small screen needs it, and
  /// otherwise fills the height (so `Spacer` works).
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    Widget body = padded
        ? Padding(
            padding: const EdgeInsets.fromLTRB(Space.screen, 28, Space.screen, 28),
            child: child,
          )
        : child;
    if (scroll) {
      body = CustomScrollView(slivers: [SliverFillRemaining(hasScrollBody: false, child: body)]);
    }
    return Scaffold(
      backgroundColor: Oh.of(context).voidColor,
      body: SafeArea(child: body),
    );
  }
}

/// The 48-high bar of an inner screen: back, title, an optional action.
class OhBar extends StatelessWidget {
  const OhBar({super.key, required this.title, this.trailing, this.onBack});

  final String title;
  final Widget? trailing;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return SizedBox(
      height: 48,
      child: Transform.translate(
        offset: const Offset(-12, 0),
        child: Row(
          children: [
            OhIconButton(
              OhIcons.back,
              label: 'Back',
              onTap: onBack ?? () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(title, style: oh.heading, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// A 48 touch target around a 24 icon.
class OhIconButton extends StatelessWidget {
  const OhIconButton(this.icon, {super.key, required this.label, required this.onTap, this.color});

  final String icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 48,
          child: Center(child: OhIcon(icon, color: color ?? Oh.of(context).text2)),
        ),
      ),
    );
  }
}

enum OhButtonKind { primary, secondary, quiet, danger }

/// A pill. Primary is the one action of a screen; quiet is a text link with a full touch target.
class OhButton extends StatelessWidget {
  const OhButton(
    this.label, {
    super.key,
    required this.onTap,
    this.kind = OhButtonKind.primary,
    this.icon,
    this.height,
  });

  final String label;
  final VoidCallback? onTap;
  final OhButtonKind kind;
  final String? icon;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final (bg, fg) = switch (kind) {
      OhButtonKind.primary => (oh.text, oh.voidColor),
      OhButtonKind.secondary => (oh.raised, oh.text),
      OhButtonKind.quiet => (Colors.transparent, oh.text2),
      OhButtonKind.danger => (oh.raised, oh.stop),
    };
    final h = height ?? (kind == OhButtonKind.quiet ? 52.0 : 60.0);
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: _Pressable(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? 0.38 : 1,
          child: Container(
            constraints: BoxConstraints(minHeight: h),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(h / 2)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  OhIcon(icon!, color: fg, size: 22),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: (kind == OhButtonKind.quiet ? oh.body.copyWith(fontSize: 15) : oh.button)
                        .copyWith(color: fg),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Scales its child down a little while a finger is on it, with the snappy spring.
class _Pressable extends StatefulWidget {
  const _Pressable({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap == null
          ? null
          : () {
              unawaited(HapticFeedback.selectionClick());
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// A round control with a label under it: 64 on Home. [lit] fills it with the beam and a glow;
/// [ring] outlines it, as for an armed alarm.
class OhRoundControl extends StatelessWidget {
  const OhRoundControl({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.lit = false,
    this.ring,
    this.size = 64,
  });

  final String icon;
  final String label;
  final VoidCallback? onTap;
  final bool lit;
  final Color? ring;
  final double size;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      toggled: lit || ring != null ? true : null,
      label: label,
      excludeSemantics: true,
      child: _Pressable(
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

/// A row of a list or a sheet: title, optional detail under it, and something on the right.
class OhRow extends StatelessWidget {
  const OhRow({
    super.key,
    required this.title,
    this.detail,
    this.value,
    this.leading,
    this.trailing,
    this.onTap,
    this.strong = false,
    this.minHeight = 54,
    this.color,
  });

  /// A row with a switch on the right; tapping anywhere toggles it.
  factory OhRow.toggle({
    Key? key,
    required String title,
    String? detail,
    required bool value,
    required ValueChanged<bool>? onChanged,
    Color? color,
    bool strong = false,
  }) => OhRow(
    key: key,
    title: title,
    detail: detail,
    strong: strong,
    minHeight: 64,
    onTap: onChanged == null ? null : () => onChanged(!value),
    trailing: ExcludeSemantics(
      child: IgnorePointer(
        child: OhSwitch(value: value, onChanged: onChanged, color: color),
      ),
    ),
  );

  final String title;
  final String? detail;

  /// Short text on the right, before the chevron.
  final String? value;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool strong;
  final double minHeight;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 14)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: (strong ? oh.rowTitleStrong : oh.rowTitle).copyWith(color: color),
                      ),
                      if (detail != null) ...[
                        const SizedBox(height: 2),
                        Text(detail!, style: oh.small),
                      ],
                    ],
                  ),
                ),
                if (value != null) ...[
                  const SizedBox(width: 14),
                  // Half the screen at most, so that a long value wraps instead of pushing the row wider.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
                    child: Text(
                      value!,
                      textAlign: TextAlign.end,
                      style: oh.body.copyWith(fontSize: 15, color: oh.text2),
                    ),
                  ),
                ],
                if (trailing != null) ...[const SizedBox(width: 14), trailing!],
                if (trailing == null && onTap != null) ...[
                  const SizedBox(width: 14),
                  OhIcon(OhIcons.chevron, size: 20, stroke: 2, color: oh.text2),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
              child: _Pressable(
                onTap: onChanged == null ? null : () => onChanged!(entry.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 56,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: entry.key == value ? (color ?? oh.text) : oh.raised,
                    borderRadius: BorderRadius.circular(28),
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
              decoration: BoxDecoration(color: oh.raised, borderRadius: BorderRadius.circular(30)),
              child: Stack(
                children: [
                  FractionallySizedBox(
                    widthFactor: fraction,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(30),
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

/// A section heading in capitals.
class OhCaps extends StatelessWidget {
  const OhCaps(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), style: Oh.of(context).caps.copyWith(color: color));
}

/// A numeral with its unit at 35% of the size, as inside the halo: "82 %".
class OhNumeral extends StatelessWidget {
  const OhNumeral(this.value, {super.key, this.unit, this.size = 104, this.caption, this.color});

  final String value;
  final String? unit;
  final double size;

  /// The word under the numeral, in capitals.
  final String? caption;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            text: value,
            style: oh.num(size, color: color),
            children: [
              if (unit != null)
                TextSpan(
                  text: ' $unit',
                  style: oh.num(size * 0.35, color: oh.text2).copyWith(letterSpacing: 0),
                ),
            ],
          ),
          maxLines: 1,
          softWrap: false,
          textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
        ),
        if (caption != null) ...[const SizedBox(height: 4), OhCaps(caption!)],
      ],
    );
  }
}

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
    return onTap == null ? panel : _Pressable(onTap: onTap, child: panel);
  }
}

/// The marks of a tap pattern: a dot for a short tap, a bar for a long one. Empty slots up to
/// [slots] are drawn unlit.
class TapMarks extends StatelessWidget {
  const TapMarks(this.pattern, {super.key, this.slots = 0, this.height = 12, this.color});

  /// Letters s and l, in either case.
  final String pattern;
  final int slots;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final taps = pattern.toLowerCase().split('').where((c) => c == 's' || c == 'l').toList();
    final count = taps.length > slots ? taps.length : slots;
    return Semantics(
      label: taps.isEmpty ? 'No taps yet' : taps.map((t) => t == 'l' ? 'long' : 'short').join(', '),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) SizedBox(width: height * 0.6),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: i < taps.length && taps[i] == 'l' ? height * 2.6 : height,
              height: height,
              decoration: BoxDecoration(
                color: i < taps.length ? (color ?? oh.text) : oh.ledOff,
                borderRadius: BorderRadius.circular(height / 2),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A faithful preview of the device's one-colour 128 by 64 display. [painter] draws on a canvas
/// of exactly 128 by 64; [lines] is a shortcut for one or two lines of centred text.
class OledPreview extends StatelessWidget {
  const OledPreview({super.key, this.painter, this.lines = const [], this.width = 128});

  final void Function(Canvas canvas, Paint ink)? painter;
  final List<String> lines;

  /// Width on screen; the height is half of it.
  final double width;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: width,
        height: width / 2,
        color: const Color(0xFF000000),
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: 128,
            height: 64,
            child: CustomPaint(
              painter: painter == null ? null : _OledPainter(painter!),
              child: lines.isEmpty
                  ? null
                  : Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (i, line) in lines.indexed)
                            Text(
                              line,
                              maxLines: 1,
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(
                                fontFamily: Oh.numerals,
                                fontWeight: FontWeight.w600,
                                fontSize: i == 0 && lines.length > 1 ? 26 : 14,
                                height: 1.05,
                                color: const Color(0xFFEAF2FF),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OledPainter extends CustomPainter {
  _OledPainter(this.draw);
  final void Function(Canvas canvas, Paint ink) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(
    canvas,
    Paint()
      ..color = const Color(0xFFEAF2FF)
      ..isAntiAlias = false,
  );

  @override
  bool shouldRepaint(_OledPainter oldDelegate) => true;
}

/// Opens a bottom sheet in the design's style: surface colour, 28 radius, a grabber.
Future<T?> showOhSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool scrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: scrollControlled,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    builder: (context) => OhSheet(child: builder(context)),
  );
}

/// The inside of a sheet: grabber, padding, room for the keyboard.
class OhSheet extends StatelessWidget {
  const OhSheet({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 12, 24, 28 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: oh.line, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 14),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// A text field in the design's style: a raised pill.
class OhField extends StatelessWidget {
  const OhField({
    super.key,
    required this.controller,
    this.hint,
    this.maxLength,
    this.onSubmitted,
    this.onChanged,
    this.autofocus = false,
    this.leading,
    this.obscure = false,
    this.action = TextInputAction.done,
  });

  final TextEditingController controller;
  final String? hint;
  final int? maxLength;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final Widget? leading;
  final bool obscure;
  final TextInputAction action;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(color: oh.raised, borderRadius: BorderRadius.circular(30)),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: TextField(
              controller: controller,
              autofocus: autofocus,
              maxLength: maxLength,
              obscureText: obscure,
              textInputAction: action,
              onSubmitted: onSubmitted,
              onChanged: onChanged,
              style: oh.body.copyWith(fontSize: 18),
              cursorColor: oh.text,
              decoration: InputDecoration(
                border: InputBorder.none,
                counterText: '',
                hintText: hint,
                hintStyle: oh.body.copyWith(fontSize: 18, color: oh.text3),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Signal strength as four bars.
class SignalBars extends StatelessWidget {
  const SignalBars(this.rssi, {super.key});
  final int rssi;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final bars = rssi >= -60
        ? 4
        : rssi >= -72
        ? 3
        : rssi >= -84
        ? 2
        : 1;
    return Semantics(
      label: 'Signal: $bars of 4 bars',
      child: SizedBox(
        width: 28,
        height: 28,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(width: 3),
              Container(
                width: 4,
                height: 6.0 + 5 * i,
                margin: const EdgeInsets.only(bottom: 4),
                decoration: BoxDecoration(
                  color: i < bars ? oh.text : oh.line,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
