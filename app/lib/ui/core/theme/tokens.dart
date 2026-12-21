import 'package:flutter/material.dart';

/// The colours a lit halo can take. Screens name the role; the theme supplies the colour.
enum HaloHue { beam, go, stray, stop, call, rain }

/// Design tokens of OpenHalo. Read them with `Oh.of(context)`.
@immutable
class Oh extends ThemeExtension<Oh> {
  const Oh({
    required this.light,
    required this.voidColor,
    required this.surface,
    required this.raised,
    required this.line,
    required this.ledOff,
    required this.text,
    required this.text2,
    required this.text3,
    required this.go,
    required this.stray,
    required this.stop,
    required this.beam,
    required this.call,
    required this.rain,
  });

  static const dark = Oh(
    light: false,
    voidColor: Color(0xFF07090C),
    surface: Color(0xFF0E1116),
    raised: Color(0xFF151A21),
    line: Color(0xFF2A333E),
    ledOff: Color(0xFF1C232C),
    text: Color(0xFFF2F5F7),
    text2: Color(0xFFA7B0BA),
    text3: Color(0xFF8A95A0),
    go: Color(0xFF3DF08B),
    stray: Color(0xFFFF9A3D),
    stop: Color(0xFFFF5A5F),
    beam: Color(0xFFDDEBFF),
    call: Color(0xFF8FDBC6),
    rain: Color(0xFF5AA9FF),
  );

  static const bright = Oh(
    light: true,
    voidColor: Color(0xFFF4F6F8),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFE9EDF1),
    line: Color(0xFFC9D1D9),
    ledOff: Color(0xFFD5DBE1),
    text: Color(0xFF0B0E12),
    text2: Color(0xFF4A5561),
    text3: Color(0xFF5F6B77),
    go: Color(0xFF0B7A3E),
    stray: Color(0xFFA84D08),
    stop: Color(0xFFC22B33),
    beam: Color(0xFF3E5F86),
    call: Color(0xFF1F7F6A),
    rain: Color(0xFF1F6FC4),
  );

  static Oh of(BuildContext context) => Theme.of(context).extension<Oh>() ?? dark;

  final bool light;

  /// The page background. Named for the dark theme, where it is nearly black.
  final Color voidColor;
  final Color surface;
  final Color raised;
  final Color line;

  /// An unlit light of the halo.
  final Color ledOff;
  final Color text;
  final Color text2;
  final Color text3;

  /// On route, connected, confirmed.
  final Color go;

  /// Off route, low battery.
  final Color stray;

  /// Alarm, refusal, destructive actions.
  final Color stop;

  /// The device's own white light; the colour of a neutral halo.
  final Color beam;
  final Color call;
  final Color rain;

  /// Paragraph text: between [text] and [text2] (#C9D1D9 in the dark theme).
  Color get soft => Color.lerp(text, text2, 0.55)!;

  /// Text or an icon on top of [beam], [go] or another lit colour.
  Color get onLit => light ? const Color(0xFFFFFFFF) : voidColor;

  Color hue(HaloHue hue) => switch (hue) {
    HaloHue.beam => beam,
    HaloHue.go => go,
    HaloHue.stray => stray,
    HaloHue.stop => stop,
    HaloHue.call => call,
    HaloHue.rain => rain,
  };

  static const sans = 'Instrument Sans';
  static const numerals = 'Barlow Semi Condensed';

  TextStyle _sans(double size, double height, int weight, {Color? color, double spacing = 0}) =>
      TextStyle(
        fontFamily: sans,
        fontSize: size,
        height: height / size,
        fontWeight: FontWeight.values[weight ~/ 100 - 1],
        // The typeface is a variable font; the axis is set as well as the weight.
        fontVariations: [FontVariation('wght', weight.toDouble())],
        letterSpacing: spacing * size,
        color: color ?? text,
      );

  /// A numeral: tabular figures, so digits do not shift as they change.
  TextStyle num(double size, {int weight = 600, Color? color}) => TextStyle(
    fontFamily: numerals,
    fontSize: size,
    height: 0.9,
    fontWeight: FontWeight.values[weight ~/ 100 - 1],
    letterSpacing: -0.02 * size,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: color ?? text,
  );

  /// 168: the distance on the riding screen.
  TextStyle get numRide => num(168);

  /// 104: the numeral inside the halo on Home.
  TextStyle get numHero => num(104);

  /// 24: small figures such as "14 °C".
  TextStyle get numM => num(24, weight: 500).copyWith(height: 1.1, letterSpacing: 0);

  TextStyle get title => _sans(28, 32, 600, spacing: -0.02);
  TextStyle get heading => _sans(18, 24, 600, spacing: -0.01);
  TextStyle get rowTitle => _sans(17, 22, 400);
  TextStyle get rowTitleStrong => _sans(20, 24, 600);
  TextStyle get body => _sans(16, 24, 400);
  TextStyle get bodyMuted => _sans(16, 24, 400, color: text2);
  TextStyle get small => _sans(13, 18, 400, color: text2);
  TextStyle get label => _sans(13, 16, 500);
  TextStyle get button => _sans(16, 20, 600);

  /// The paragraph under a title, in [soft].
  TextStyle get lead => body.copyWith(color: soft);

  /// A quieter paragraph after the [lead]: what happens without this.
  TextStyle get note => body.copyWith(fontSize: 14, height: 1.5, color: text2);

  /// The large title of a screen or a step, such as "Tap your code".
  TextStyle headline(double size, {double height = 1.12}) =>
      title.copyWith(fontSize: size, height: height, letterSpacing: -0.02 * size);

  /// Section headings and the word under a numeral: upper case, widely spaced, never below 12.
  TextStyle get caps => _sans(12, 16, 600, color: text2, spacing: 0.14);

  @override
  Oh copyWith() => this;

  @override
  Oh lerp(covariant Oh? other, double t) => t < 0.5 || other == null ? this : other;
}

/// Spacing steps of the design.
abstract final class Space {
  static const xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0, xxl = 28.0, x3 = 36.0, x4 = 48.0;

  /// Left and right margin of every screen.
  static const screen = 24.0;
}

/// Corner radii that recur across the screens.
abstract final class Radii {
  /// Cards, sheets, alerts and the selected row of a list.
  static const card = 28.0;

  /// Text fields and slider tracks.
  static const field = 30.0;
}

/// Widths the layout is measured against.
abstract final class Breakpoints {
  /// The phone width the layout is drawn for; narrower phones scale sizes down.
  static const designWidth = 412.0;
}

/// Springs for the app's motion. Always start them from the current value and velocity.
abstract final class Springs {
  /// Halo travel and sheets: about 450 ms.
  static const standard = SpringDescription(mass: 1, stiffness: 180, damping: 22);

  /// Anything under a finger: about 280 ms.
  static const snappy = SpringDescription(mass: 1, stiffness: 420, damping: 34);

  /// Anything chasing live data: critically damped.
  static const track = SpringDescription(mass: 1, stiffness: 60, damping: 15.5);

  /// One overshoot: first pairing, arrival, goal reached.
  static const swell = SpringDescription(mass: 1, stiffness: 120, damping: 12);
}

ThemeData ohTheme(Oh oh) {
  final scheme = ColorScheme(
    brightness: oh.light ? Brightness.light : Brightness.dark,
    primary: oh.text,
    onPrimary: oh.voidColor,
    secondary: oh.go,
    onSecondary: oh.onLit,
    error: oh.stop,
    onError: oh.onLit,
    surface: oh.surface,
    onSurface: oh.text,
    surfaceContainerHighest: oh.raised,
    outline: oh.line,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    extensions: [oh],
    scaffoldBackgroundColor: oh.voidColor,
    fontFamily: Oh.sans,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textTheme: TextTheme(bodyMedium: oh.body, bodyLarge: oh.body, titleLarge: oh.title),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: oh.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.card)),
      ),
    ),
    dialogTheme: DialogThemeData(backgroundColor: oh.surface, surfaceTintColor: Colors.transparent),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: oh.raised,
      contentTextStyle: oh.body,
      behavior: SnackBarBehavior.floating,
      shape: const StadiumBorder(),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: oh.text,
      selectionColor: oh.beam.withValues(alpha: 0.3),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}
