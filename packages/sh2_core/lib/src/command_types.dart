/// Front light behaviour.
enum LightMode { steady, blinking }

/// Icon shown on the display with a notification.
enum NotificationIcon {
  call(0),
  message(1),
  storm(32),
  horn(64),
  clock(65),
  home(66),
  work(67),
  stopNavigation(68),
  error(69);

  const NotificationIcon(this.id);
  final int id;
}

/// A colour of the LED ring: hue, saturation and value, each 0 to 255.
class HaloColor {
  const HaloColor(this.hue, this.saturation, this.value);
  final int hue;
  final int saturation;
  final int value;

  List<int> get bytes => [hue & 0xff, saturation & 0xff, value & 0xff];

  static const green = HaloColor(85, 255, 255);
  static const blue = HaloColor(170, 220, 255);
  static const teal = HaloColor(143, 219, 198);
  static const red = HaloColor(253, 237, 255);
}

/// States of the firmware's alarm demonstration.
enum AlarmDemo { off, armed, disarmed, warning, siren }

/// Cards of the device's carousel, in the firmware's order. The index is the card's bit in the
/// carousel mask.
enum HaloCard {
  navigation,
  goal,
  distance,
  time,
  speed,
  calories,
  clock,
  averageSpeed,
  co2,
  battery;

  int get bit => 1 << index;
}

/// The tap code of the alarm: up to 8 taps, each short or long.
class TapCode {
  /// [taps] holds one entry per tap: true for a long tap.
  TapCode(List<bool> taps) : taps = List.unmodifiable(taps) {
    if (taps.length > 8) throw ArgumentError('a tap code has at most 8 taps');
  }

  /// Parses a pattern such as "SLSLS" (S short, L long).
  factory TapCode.parse(String pattern) {
    final upper = pattern.toUpperCase();
    if (!RegExp(r'^[SL]{0,8}$').hasMatch(upper)) {
      throw FormatException('a tap code is up to 8 letters S or L', pattern);
    }
    return TapCode([for (final c in upper.split('')) c == 'L']);
  }

  final List<bool> taps;

  /// Bit i is set when tap i is long.
  int get bits {
    var out = 0;
    for (var i = 0; i < taps.length; i++) {
      if (taps[i]) out |= 1 << i;
    }
    return out;
  }

  int get length => taps.length;

  @override
  String toString() => taps.map((long) => long ? 'L' : 'S').join();
}
