/// The app's line icons: the [OhIcons] markup and the [OhIcon] widget that draws it.
library;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/tokens.dart';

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
  static const play = '<path d="M8 5l11 7-11 7z"/>';

  /// Two stacked sheets: map layers, and the SmartHalo logo on the device.
  static const layers = '<path d="M12 4l9 5-9 5-9-5z"/><path d="M3 14l9 5 9-5"/>';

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
