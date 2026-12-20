import 'dart:typed_data';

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

/// Builders of the plaintext commands `[service, command, ...arguments]`.
abstract final class Sh2Commands {
  static Uint8List _b(List<int> bytes) => Uint8List.fromList(bytes);

  // Service 0: authentication, handled by the nRF52.
  static Uint8List getVersions() => _b([0, 0]);
  static Uint8List getPeripheralPublicKey() => _b([0, 1]);
  static Uint8List setCentralPublicKey(Uint8List xy) => _b([0, 2, ...xy]);
  static Uint8List authenticate(List<int> password) => _b([0, 3, ...password]);

  /// [password] is 32 bytes, or empty to un-pair the device.
  static Uint8List setPassword(List<int> password) => _b([0, 4, ...password]);
  static Uint8List getSerial([int index = 0]) => _b([0, 5, index]);
  static Uint8List getSeed() => _b([0, 6]);
  static Uint8List resetPassword(Uint8List challenge) => _b([0, 7, ...challenge]);

  // Service 1: LED ring, display and front light.
  /// With [onlyWhileMoving], the firmware runs the light itself: on while the bike moves, off
  /// about 24 seconds after it stops.
  static Uint8List frontLight({required bool on, bool onlyWhileMoving = false}) =>
      _b([1, 4, on ? 1 : 0, onlyWhileMoving ? 1 : 0]);

  /// [brightness] is a percentage from 10 to 100. The device keeps these settings in memory
  /// only, so they are sent again on each connection; [silent] then keeps the display from
  /// showing the mode.
  static Uint8List frontLightSettings({
    required LightMode mode,
    required int brightness,
    bool silent = false,
  }) => _b([1, 16, mode.index, brightness.clamp(10, 100), 0, silent ? 1 : 0]);

  /// The same settings in the short form, the only one that lifts the lock a new device has on
  /// blinking. Needed once per device, before blinking is first used.
  static Uint8List frontLightUnlockBlinking({required LightMode mode, required int brightness}) =>
      _b([1, 16, mode.index, brightness.clamp(10, 100), 0]);

  static Uint8List animationOff() => _b([1, 14]);

  /// Brightness of the LED ring, 0 to 255.
  static Uint8List ringBrightness(int value) => _b([1, 15, value.clamp(0, 255)]);

  /// Pulses the ring in [color] and shows [icon] and [text] on the display for about
  /// `0.7 + 0.5 x repeat` seconds. The firmware keeps 29 characters of text.
  static Uint8List notification({
    required NotificationIcon icon,
    required String text,
    HaloColor color = HaloColor.blue,
    int repeat = 3,
  }) {
    // The firmware ignores the second colour and the four timings, but expects them.
    const timings = [0, 200, 0, 50, 0, 100, 0, 10];
    return _b([
      1, 7, ...color.bytes, color.hue & 0xff, color.saturation & 0xff, 0, ...timings,
      // A repeat of 130 or more overflows the firmware's 16-bit duration.
      repeat.clamp(0, 129), icon.id, ...encodeText(text),
    ]);
  }

  static Uint8List notificationOff() => _b([1, 8]);

  /// The ring pulse and call icon of an incoming call, for about 30 seconds or until
  /// [notificationOff]. Pair it with [playSound] of [callTrack].
  static Uint8List incomingCall(String text) => _b([
    1, 7, ...HaloColor.teal.bytes, HaloColor.teal.hue, HaloColor.teal.saturation, 0, //
    0, 100, 1, 0, 0, 100, 0, 0, 60, NotificationIcon.call.id, ...encodeText(text),
  ]);

  /// Blue pulses and the storm icon for about 6 seconds.
  static Uint8List rainAlert(String text) =>
      notification(icon: NotificationIcon.storm, text: text, color: HaloColor.blue, repeat: 10);

  /// Red pulses and a question mark: the official app's error animation.
  static Uint8List errorNotification(String text) =>
      notification(icon: NotificationIcon.error, text: text, color: HaloColor.red, repeat: 3);

  /// The logo animation.
  static Uint8List logo() => _b([1, 0]);

  /// Shows the time on the ring for [duration]: hours in teal, minutes in white.
  static Uint8List showClock(
    DateTime time, {
    Duration duration = const Duration(seconds: 5),
    bool is24h = true,
  }) {
    final ms = duration.inMilliseconds.clamp(0, 0xffff);
    return _b([
      1,
      28,
      time.hour,
      128,
      255,
      128,
      time.minute,
      0,
      0,
      255,
      ms >> 8,
      ms & 0xff,
      1,
      0,
      0,
      is24h ? 1 : 0, //
    ]);
  }

  static Uint8List clockOff() => _b([1, 29]);

  /// A progress ring filled to [percent].
  static Uint8List progress(int percent, {Duration period = const Duration(seconds: 2)}) {
    final ms = period.inMilliseconds.clamp(0, 0xffff);
    return _b([1, 5, 128, 255, 128, 0, 0, 255, ms >> 8, ms & 0xff, percent.clamp(0, 100), 0]);
  }

  static Uint8List progressOff() => _b([1, 6]);

  /// The ring draws its own battery level.
  static Uint8List showBattery() => _b([1, 31]);

  /// The animation that teaches the touch gestures.
  static Uint8List touchTutorial() => _b([1, 37]);

  /// Plays one state of the firmware's alarm demonstration. [AlarmDemo.siren] is the real siren
  /// at full volume and counts as a trigger in the alarm report.
  static Uint8List alarmDemo(AlarmDemo state, {int progress = 0}) =>
      _b([1, 25, state.index, progress.clamp(0, 100)]);

  // Service 1: carousel cards. The device asks for the content of the card it shows about once
  // a second (see CardRequestEvent); a frame with the header alone only changes the mask.

  static List<int> _card(HaloCard card, int mask) => [
    1,
    35,
    card.index,
    mask & 0xff,
    (mask >> 8) & 0xff,
    0,
    0,
  ];

  /// Sets which cards the device cycles through, without moving it.
  static Uint8List cardMask(int mask) => _b(_card(HaloCard.navigation, mask));

  static Uint8List cardClock(int mask, DateTime time, {bool is24h = true}) => _b([
    ..._card(HaloCard.clock, mask),
    time.hour,
    0,
    0,
    220,
    time.minute,
    143,
    219,
    198,
    0x13,
    0x88,
    1,
    1,
    1, //
    is24h ? 1 : 0,
  ]);

  /// The device draws its own level.
  static Uint8List cardBattery(int mask) => _b(_card(HaloCard.battery, mask));

  /// Below 5 km/h the device shows a snail.
  static Uint8List cardSpeed(int mask, double kmh, {bool metric = true}) {
    final moving = kmh >= 5;
    final gauge = moving ? (kmh / 40 * 100).round().clamp(0, 100) : 0;
    final shown = moving ? (metric ? kmh : kmh / 1.609344).round().clamp(0, 255) : 0;
    return _b([..._card(HaloCard.speed, mask), gauge, shown, metric ? 0 : 1]);
  }

  static Uint8List cardDistance(int mask, int metres, {bool metric = true}) =>
      _b([..._card(HaloCard.distance, mask), ..._distance(metres, metric)]);

  /// Ride time; the device shows at most 18 h 12 min.
  static Uint8List cardTime(int mask, Duration elapsed) {
    final seconds = elapsed.inSeconds.clamp(0, 0xffff);
    return _b([..._card(HaloCard.time, mask), seconds >> 8, seconds & 0xff]);
  }

  /// Average and current speed. The average is never sent as 0: the device divides by it.
  static Uint8List cardAverageSpeed(
    int mask, {
    required double averageKmh,
    required double currentKmh,
    bool metric = true,
  }) {
    final average = (averageKmh * 1000).round();
    return _b([
      ..._card(HaloCard.averageSpeed, mask),
      ..._distance(average < 1 ? 1 : average, metric),
      ..._distance((currentKmh * 1000).round(), metric),
      38,
      234,
      249,
      0,
      0,
      255,
      ...turnColor.bytes,
    ]);
  }

  /// A goal filled to [percent], as a card.
  static Uint8List cardGoal(int mask, int percent) => _b([
    ..._card(HaloCard.goal, mask),
    128,
    255,
    128,
    0,
    0,
    255,
    0x07,
    0xd0,
    percent.clamp(0, 100),
    1, //
  ]);

  // Service 1: navigation. Angles are degrees, 0 straight ahead, positive to the right.
  // Distances are metres; the device shows feet and miles when [metric] is false.

  /// Colour of turn arcs and of the destination.
  static const turnColor = HaloColor(67, 255, 255);

  /// Colour of the pointer that leads back to the route.
  static const offRouteColor = HaloColor(30, 255, 255);

  /// Announces a route on the display.
  static Uint8List navIntro(String title) => _b([1, 32, 2, ...encodeText(title)]);

  /// Shows card [index] of the carousel and sets which cards exist. Mask bits: 0 navigation,
  /// 1 goal, 2 distance, 3 time, 4 speed, 5 calories, 6 clock, 7 average speed, 8 CO2, 9 battery.
  static Uint8List carouselPosition(int index, int mask) =>
      _b([1, 36, index, mask & 0xff, (mask >> 8) & 0xff, 0, 0]);

  /// Cards of the official app while navigating: all but goal and CO2.
  static const navCarouselMask = 0x02fd;

  /// Content of the carousel's navigation card, which the device asks for while it shows it.
  static Uint8List navCard({
    required int distance,
    required int angle,
    required String text,
    bool metric = true,
  }) => _b([
    1, 35, 0, navCarouselMask & 0xff, navCarouselMask >> 8, 0, 0, //
    ..._distance(distance, metric), ..._angle(angle), 0, 0, 0xdc, ...encodeText(text),
  ]);

  /// A turn arc on the ring with instruction and distance on the display. [progress] runs from
  /// 0 (far) to 100 (turn now). A second arc announces the turn after it when [nextProgress] is
  /// above 0. [returning] marks an arc that leads back onto the route.
  static Uint8List navTurn({
    required int angle,
    required int progress,
    required int distance,
    required String text,
    int nextAngle = 0,
    int nextProgress = 0,
    int nextDistance = 0,
    bool returning = false,
    bool metric = true,
    HaloColor color = turnColor,
  }) => _b([
    1, 17, ...color.bytes, ..._angle(angle), progress.clamp(0, 100) | (returning ? 0x80 : 0), //
    ...color.bytes, ..._angle(nextAngle), nextProgress.clamp(0, 100),
    ..._distance(distance, metric), ..._distance(nextDistance, metric), ...encodeText(text),
  ]);

  /// The full ring of the destination, with [text] and distance on the display.
  static Uint8List navDestination({
    required int progress,
    required int distance,
    required String text,
    bool metric = true,
  }) => _b([
    1,
    1,
    ...turnColor.bytes,
    0,
    progress.clamp(0, 100),
    ..._distance(distance, metric),
    ...encodeText(text),
  ]);

  /// A pointer on the ring, used to lead back to the route. The firmware only draws it while the
  /// bike moves.
  static Uint8List navPointer({
    required int angle,
    required int distance,
    required String text,
    bool metric = true,
    HaloColor color = offRouteColor,
  }) => _b([
    1,
    22,
    ...color.bytes,
    ..._angle(angle),
    ..._distance(distance, metric),
    ...encodeText(text),
  ]);

  /// The spinning pointer shown while the direction of travel is unknown.
  static Uint8List navPointerStandby({
    required int distance,
    required String text,
    bool metric = true,
  }) => _b([1, 24, ...offRouteColor.bytes, ..._distance(distance, metric), ...encodeText(text)]);

  /// "Turn around" on the display with a red ring.
  static Uint8List navTurnAround({
    required int distance,
    required String text,
    bool metric = true,
  }) =>
      _b([1, 1, ...HaloColor.red.bytes, 8, 0, ..._distance(distance, metric), ...encodeText(text)]);

  /// The white spiral shown while a new route is computed.
  static Uint8List navReroute() => _b([1, 2]);

  static Uint8List navPointerOff() => _b([1, 23]);
  static Uint8List navOff() => _b([1, 3]);

  static List<int> _angle(int degrees) {
    final v = degrees.clamp(-32768, 32767) & 0xffff;
    return [v >> 8, v & 0xff];
  }

  /// 4 bytes big-endian; bit 31 marks feet.
  static List<int> _distance(int metres, bool metric) {
    final positive = metres < 0 ? 0 : metres;
    final v = (metric ? positive : (positive * 3.2808399).round()) & 0x7fffffff;
    return [(v >> 24) | (metric ? 0 : 0x80), (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff];
  }

  // Service 2: sound.

  /// Plays [track] `repeat + 1` times. A track is a list of notes, each 4 bytes: frequency in Hz
  /// and duration in ms, both big-endian. The firmware ignores a volume above 100.
  static Uint8List playSound(List<int> track, {int volume = 50, int repeat = 0}) =>
      _b([2, 0, volume.clamp(0, 100), repeat & 0xff, ...track]);

  static Uint8List stopSound() => _b([2, 1]);
  static Uint8List touchSounds({required bool on, int volume = 40}) =>
      _b([2, 2, volume.clamp(0, 100), on ? 1 : 0]);

  /// Builds a track from (frequency Hz, duration ms) pairs. Frequency 0 is silence.
  static List<int> track(List<(int, int)> notes) => [
    for (final (frequency, duration) in notes) ...[
      (frequency >> 8) & 0xff,
      frequency & 0xff,
      (duration >> 8) & 0xff,
      duration & 0xff,
    ],
  ];

  /// Sounds of the official app.
  static final hornTrack = track(const [(466, 250), (0, 100), (466, 500), (0, 0)]);
  static final infoTrack = track(const [(261, 88), (349, 99), (329, 57)]);
  static final turnAheadTrack = track(const [(293, 64), (391, 86)]);
  static final wrongWayTrack = track(const [(440, 150), (330, 250)]);

  /// The official ringtone: play it with volume 50 and repeat 18 for about 30 seconds.
  static final callTrack = [
    for (var i = 0; i < 4; i++) ...track(const [(466, 80), (369, 80)]),
    ...track(const [(0, 1000)]),
  ];
  static final arrivalTrack = track(const [(261, 81), (329, 107), (391, 105), (523, 195)]);

  // Service 3: alarm.

  /// Reads the alarm report; its counter resets on every read.
  static Uint8List alarmReport() => _b([3, 0]);
  static Uint8List alarmGetSeed() => _b([3, 1]);

  /// Stores the alarm configuration. With [armed], the device arms itself whenever no phone is
  /// connected and it is not charging; [tapCode] disarms it by hand. [seed] comes from
  /// [alarmGetSeed].
  static Uint8List alarmConfigure({
    required Uint8List seed,
    required TapCode tapCode,
    required bool armed,
    bool vigilant = false,
  }) => _b([3, 3, ...seed.take(4), tapCode.bits, tapCode.length, armed ? 1 : 0, vigilant ? 1 : 0]);

  // Service 4: device.
  static Uint8List getState() => _b([4, 1]);
  static Uint8List setName(String name) => _b([4, 2, ...encodeText(name, terminated: false)]);
  static Uint8List shutdown() => _b([4, 4]);

  /// Sets the clock and the language (two letters, such as "en").
  static Uint8List localization(DateTime time, String language) {
    var seconds = time.millisecondsSinceEpoch ~/ 1000;
    final bytes = <int>[];
    for (var i = 0; i < 8; i++) {
      bytes.add(seconds & 0xff);
      seconds >>= 8;
    }
    return _b([4, 6, ...bytes, ...encodeText(language, max: 2, terminated: false)]);
  }

  /// Encodes [text] as ISO-8859-1, at most [max] characters. Characters outside that set become
  /// a question mark.
  static List<int> encodeText(String text, {int max = 29, bool terminated = true}) {
    final units = text.runes
        .map((rune) => _plainPunctuation[rune] ?? rune)
        .take(max)
        .map((rune) => rune > 0 && rune <= 0xff ? rune : 0x3f);
    return [...units, if (terminated) 0];
  }

  /// Typographic punctuation, common in street and place names, as its ISO-8859-1 equivalent.
  static const _plainPunctuation = {
    0x2018: 0x27, 0x2019: 0x27, 0x201c: 0x22, 0x201d: 0x22, // quotes
    0x2010: 0x2d, 0x2013: 0x2d, 0x2014: 0x2d, // hyphen and dashes
    0x2026: 0x2e, 0x00a0: 0x20, 0x202f: 0x20, // ellipsis, non-breaking spaces
  };
}
