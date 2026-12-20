import 'dart:typed_data';

import 'command_types.dart';
import 'encoding.dart' as enc;
import 'opcodes.dart';

/// Builders of the plaintext commands `[service, command, ...arguments]`.
abstract final class Sh2Commands {
  static Uint8List _auth(int op, [List<int> args = const []]) =>
      _command(Sh2Service.auth, op, args);
  static Uint8List _display(int op, [List<int> args = const []]) =>
      _command(Sh2Service.display, op, args);
  static Uint8List _sound(int op, [List<int> args = const []]) =>
      _command(Sh2Service.sound, op, args);
  static Uint8List _alarm(int op, [List<int> args = const []]) =>
      _command(Sh2Service.alarm, op, args);
  static Uint8List _device(int op, [List<int> args = const []]) =>
      _command(Sh2Service.device, op, args);
  static Uint8List _command(int service, int op, List<int> args) =>
      Uint8List.fromList([service, op, ...args]);

  // Service 0: authentication.
  static Uint8List getVersions() => _auth(Sh2AuthOp.getVersions);
  static Uint8List getPeripheralPublicKey() => _auth(Sh2AuthOp.getPeripheralPublicKey);
  static Uint8List setCentralPublicKey(Uint8List xy) => _auth(Sh2AuthOp.setCentralPublicKey, xy);
  static Uint8List authenticate(List<int> password) => _auth(Sh2AuthOp.authenticate, password);

  /// [password] is 32 bytes, or empty to un-pair the device.
  static Uint8List setPassword(List<int> password) => _auth(Sh2AuthOp.setPassword, password);
  static Uint8List getSerial([int index = 0]) => _auth(Sh2AuthOp.getSerial, [index]);
  static Uint8List getSeed() => _auth(Sh2AuthOp.getSeed);
  static Uint8List resetPassword(Uint8List challenge) => _auth(Sh2AuthOp.resetPassword, challenge);

  // Service 1: LED ring, display and front light.
  /// With [onlyWhileMoving], the firmware runs the light itself: on while the bike moves, off
  /// about 24 seconds after it stops.
  static Uint8List frontLight({required bool on, bool onlyWhileMoving = false}) =>
      _display(Sh2DisplayOp.frontLight, [on ? 1 : 0, onlyWhileMoving ? 1 : 0]);

  /// [brightness] is a percentage from 10 to 100. The device keeps these settings in memory
  /// only, so they are sent again on each connection; [silent] then keeps the display from
  /// showing the mode.
  static Uint8List frontLightSettings({
    required LightMode mode,
    required int brightness,
    bool silent = false,
  }) => _display(Sh2DisplayOp.frontLightSettings, [
    mode.index,
    brightness.clamp(10, 100),
    0,
    silent ? 1 : 0,
  ]);

  /// The same settings in the short form, the only one that lifts the lock a new device has on
  /// blinking. Needed once per device, before blinking is first used.
  static Uint8List frontLightUnlockBlinking({required LightMode mode, required int brightness}) =>
      _display(Sh2DisplayOp.frontLightSettings, [mode.index, brightness.clamp(10, 100), 0]);

  static Uint8List animationOff() => _display(Sh2DisplayOp.animationOff);

  /// Brightness of the LED ring, 0 to 255.
  static Uint8List ringBrightness(int value) =>
      _display(Sh2DisplayOp.ringBrightness, [value.clamp(0, 255)]);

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
    return _display(Sh2DisplayOp.notification, [
      ...color.bytes, color.hue & 0xff, color.saturation & 0xff, 0, ...timings,
      // A repeat of 130 or more overflows the firmware's 16-bit duration.
      repeat.clamp(0, 129), icon.id, ...enc.encodeText(text),
    ]);
  }

  static Uint8List notificationOff() => _display(Sh2DisplayOp.notificationOff);

  /// The ring pulse and call icon of an incoming call, for about 30 seconds or until
  /// [notificationOff]. Pair it with [playSound] of [callTrack].
  static Uint8List incomingCall(String text) => _display(Sh2DisplayOp.notification, [
    ...HaloColor.teal.bytes, HaloColor.teal.hue, HaloColor.teal.saturation, 0, //
    0, 100, 1, 0, 0, 100, 0, 0, 60, NotificationIcon.call.id, ...enc.encodeText(text),
  ]);

  /// Blue pulses and the storm icon for about 6 seconds.
  static Uint8List rainAlert(String text) =>
      notification(icon: NotificationIcon.storm, text: text, color: HaloColor.blue, repeat: 10);

  /// Red pulses and a question mark: the official app's error animation.
  static Uint8List errorNotification(String text) =>
      notification(icon: NotificationIcon.error, text: text, color: HaloColor.red, repeat: 3);

  /// The logo animation.
  static Uint8List logo() => _display(Sh2DisplayOp.logo);

  /// Shows the time on the ring for [duration]: hours in teal, minutes in white.
  static Uint8List showClock(
    DateTime time, {
    Duration duration = const Duration(seconds: 5),
    bool is24h = true,
  }) => _display(Sh2DisplayOp.showClock, [
    time.hour, 128, 255, 128, //
    time.minute, 0, 0, 255,
    ...enc.encodeUint16(duration.inMilliseconds), 1, 0, 0, is24h ? 1 : 0,
  ]);

  static Uint8List clockOff() => _display(Sh2DisplayOp.clockOff);

  /// A progress ring filled to [percent].
  static Uint8List progress(int percent, {Duration period = const Duration(seconds: 2)}) =>
      _display(Sh2DisplayOp.progress, [
        128, 255, 128, 0, 0, 255, //
        ...enc.encodeUint16(period.inMilliseconds), percent.clamp(0, 100), 0,
      ]);

  static Uint8List progressOff() => _display(Sh2DisplayOp.progressOff);

  /// The ring draws its own battery level.
  static Uint8List showBattery() => _display(Sh2DisplayOp.showBattery);

  /// The animation that teaches the touch gestures.
  static Uint8List touchTutorial() => _display(Sh2DisplayOp.touchTutorial);

  /// Plays one state of the firmware's alarm demonstration. [AlarmDemo.siren] is the real siren
  /// at full volume and counts as a trigger in the alarm report.
  static Uint8List alarmDemo(AlarmDemo state, {int progress = 0}) =>
      _display(Sh2DisplayOp.alarmDemo, [state.index, progress.clamp(0, 100)]);

  // Service 1: carousel cards. The device asks for the content of the card it shows about once
  // a second (see CardRequestEvent); a frame with the header alone only changes the mask.

  static Uint8List _card(HaloCard card, int mask, [List<int> content = const []]) =>
      _display(Sh2DisplayOp.card, [card.index, ..._mask(mask), ...content]);

  /// The carousel mask, little-endian, then two unused bytes.
  static List<int> _mask(int mask) => [mask & 0xff, (mask >> 8) & 0xff, 0, 0];

  /// Sets which cards the device cycles through, without moving it.
  static Uint8List cardMask(int mask) => _card(HaloCard.navigation, mask);

  static Uint8List cardClock(int mask, DateTime time, {bool is24h = true}) =>
      _card(HaloCard.clock, mask, [
        time.hour, 0, 0, 220, //
        time.minute, 143, 219, 198,
        0x13, 0x88, 1, 1, 1, is24h ? 1 : 0,
      ]);

  /// The device draws its own level.
  static Uint8List cardBattery(int mask) => _card(HaloCard.battery, mask);

  /// Below 5 km/h the device shows a snail.
  static Uint8List cardSpeed(int mask, double kmh, {bool metric = true}) {
    final moving = kmh >= 5;
    final gauge = moving ? (kmh / 40 * 100).round().clamp(0, 100) : 0;
    final shown = moving ? (metric ? kmh : kmh / 1.609344).round().clamp(0, 255) : 0;
    return _card(HaloCard.speed, mask, [gauge, shown, metric ? 0 : 1]);
  }

  static Uint8List cardDistance(int mask, int metres, {bool metric = true}) =>
      _card(HaloCard.distance, mask, enc.encodeDistance(metres, metric: metric));

  /// Ride time; the device shows at most 18 h 12 min.
  static Uint8List cardTime(int mask, Duration elapsed) =>
      _card(HaloCard.time, mask, enc.encodeUint16(elapsed.inSeconds));

  /// Average and current speed. The average is never sent as 0: the device divides by it.
  static Uint8List cardAverageSpeed(
    int mask, {
    required double averageKmh,
    required double currentKmh,
    bool metric = true,
  }) {
    final average = (averageKmh * 1000).round();
    return _card(HaloCard.averageSpeed, mask, [
      ...enc.encodeDistance(average < 1 ? 1 : average, metric: metric),
      ...enc.encodeDistance((currentKmh * 1000).round(), metric: metric),
      38, 234, 249, 0, 0, 255, ...turnColor.bytes, //
    ]);
  }

  /// A goal filled to [percent], as a card.
  static Uint8List cardGoal(int mask, int percent) => _card(HaloCard.goal, mask, [
    128, 255, 128, 0, 0, 255, 0x07, 0xd0, percent.clamp(0, 100), 1, //
  ]);

  // Service 1: navigation. Angles are degrees, 0 straight ahead, positive to the right.
  // Distances are metres; the device shows feet and miles when [metric] is false.

  /// Colour of turn arcs and of the destination.
  static const turnColor = HaloColor(67, 255, 255);

  /// Colour of the pointer that leads back to the route.
  static const offRouteColor = HaloColor(30, 255, 255);

  /// Announces a route on the display.
  static Uint8List navIntro(String title) =>
      _display(Sh2DisplayOp.navIntro, [2, ...enc.encodeText(title)]);

  /// Shows card [index] of the carousel and sets which cards exist. Mask bits: 0 navigation,
  /// 1 goal, 2 distance, 3 time, 4 speed, 5 calories, 6 clock, 7 average speed, 8 CO2, 9 battery.
  static Uint8List carouselPosition(int index, int mask) =>
      _display(Sh2DisplayOp.carouselPosition, [index, ..._mask(mask)]);

  /// Cards of the official app while navigating: all but goal and CO2.
  static const navCarouselMask = 0x02fd;

  /// Content of the carousel's navigation card, which the device asks for while it shows it.
  static Uint8List navCard({
    required int distance,
    required int angle,
    required String text,
    bool metric = true,
  }) => _card(HaloCard.navigation, navCarouselMask, [
    ...enc.encodeDistance(distance, metric: metric), ...enc.encodeAngle(angle), 0, 0, 0xdc, //
    ...enc.encodeText(text),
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
  }) => _display(Sh2DisplayOp.navTurn, [
    ...color.bytes, ...enc.encodeAngle(angle), progress.clamp(0, 100) | (returning ? 0x80 : 0), //
    ...color.bytes, ...enc.encodeAngle(nextAngle), nextProgress.clamp(0, 100),
    ...enc.encodeDistance(distance, metric: metric),
    ...enc.encodeDistance(nextDistance, metric: metric),
    ...enc.encodeText(text),
  ]);

  /// The full ring of the destination, with [text] and distance on the display.
  static Uint8List navDestination({
    required int progress,
    required int distance,
    required String text,
    bool metric = true,
  }) => _display(Sh2DisplayOp.navFullRing, [
    ...turnColor.bytes, 0, progress.clamp(0, 100), //
    ...enc.encodeDistance(distance, metric: metric), ...enc.encodeText(text),
  ]);

  /// A pointer on the ring, used to lead back to the route. The firmware only draws it while the
  /// bike moves.
  static Uint8List navPointer({
    required int angle,
    required int distance,
    required String text,
    bool metric = true,
    HaloColor color = offRouteColor,
  }) => _display(Sh2DisplayOp.navPointer, [
    ...color.bytes, ...enc.encodeAngle(angle), //
    ...enc.encodeDistance(distance, metric: metric), ...enc.encodeText(text),
  ]);

  /// The spinning pointer shown while the direction of travel is unknown.
  static Uint8List navPointerStandby({
    required int distance,
    required String text,
    bool metric = true,
  }) => _display(Sh2DisplayOp.navPointerStandby, [
    ...offRouteColor.bytes, ...enc.encodeDistance(distance, metric: metric), //
    ...enc.encodeText(text),
  ]);

  /// "Turn around" on the display with a red ring.
  static Uint8List navTurnAround({
    required int distance,
    required String text,
    bool metric = true,
  }) => _display(Sh2DisplayOp.navFullRing, [
    ...HaloColor.red.bytes, 8, 0, //
    ...enc.encodeDistance(distance, metric: metric), ...enc.encodeText(text),
  ]);

  /// The white spiral shown while a new route is computed.
  static Uint8List navReroute() => _display(Sh2DisplayOp.navReroute);

  static Uint8List navPointerOff() => _display(Sh2DisplayOp.navPointerOff);
  static Uint8List navOff() => _display(Sh2DisplayOp.navOff);

  // Service 2: sound.

  /// Plays [track] `repeat + 1` times. A track is a list of notes, each 4 bytes: frequency in Hz
  /// and duration in ms, both big-endian. The firmware ignores a volume above 100.
  static Uint8List playSound(List<int> track, {int volume = 50, int repeat = 0}) =>
      _sound(Sh2SoundOp.play, [volume.clamp(0, 100), repeat & 0xff, ...track]);

  static Uint8List stopSound() => _sound(Sh2SoundOp.stop);
  static Uint8List touchSounds({required bool on, int volume = 40}) =>
      _sound(Sh2SoundOp.touchSounds, [volume.clamp(0, 100), on ? 1 : 0]);

  /// Builds a track from (frequency Hz, duration ms) pairs. Frequency 0 is silence. The list
  /// cannot be changed.
  static List<int> track(List<(int, int)> notes) => enc.encodeTrack(notes);

  /// Sounds of the official app.
  static final hornTrack = track(const [(466, 250), (0, 100), (466, 500), (0, 0)]);
  static final infoTrack = track(const [(261, 88), (349, 99), (329, 57)]);
  static final turnAheadTrack = track(const [(293, 64), (391, 86)]);
  static final wrongWayTrack = track(const [(440, 150), (330, 250)]);

  /// The official ringtone: play it with volume 50 and repeat 18 for about 30 seconds.
  static final callTrack = track(const [
    (466, 80), (369, 80), (466, 80), (369, 80), (466, 80), (369, 80), (466, 80), (369, 80), //
    (0, 1000),
  ]);
  static final arrivalTrack = track(const [(261, 81), (329, 107), (391, 105), (523, 195)]);

  // Service 3: alarm.

  /// Reads the alarm report; its counter resets on every read.
  static Uint8List alarmReport() => _alarm(Sh2AlarmOp.report);
  static Uint8List alarmGetSeed() => _alarm(Sh2AlarmOp.getSeed);

  /// Stores the alarm configuration. With [armed], the device arms itself whenever no phone is
  /// connected and it is not charging; [tapCode] disarms it by hand. [seed] comes from
  /// [alarmGetSeed].
  static Uint8List alarmConfigure({
    required Uint8List seed,
    required TapCode tapCode,
    required bool armed,
    bool vigilant = false,
  }) => _alarm(Sh2AlarmOp.configure, [
    ...seed.take(4),
    tapCode.bits,
    tapCode.length,
    armed ? 1 : 0,
    vigilant ? 1 : 0,
  ]);

  // Service 4: device.
  static Uint8List getState() => _device(Sh2DeviceOp.getState);
  static Uint8List setName(String name) =>
      _device(Sh2DeviceOp.setName, enc.encodeText(name, terminated: false));
  static Uint8List shutdown() => _device(Sh2DeviceOp.shutdown);

  /// Sets the clock and the language (two letters, such as "en"). The time goes as 8 bytes of
  /// Unix seconds, little-endian.
  static Uint8List localization(DateTime time, String language) {
    final seconds = time.millisecondsSinceEpoch ~/ 1000;
    return _device(Sh2DeviceOp.localization, [
      for (var i = 0; i < 8; i++) (seconds >> (8 * i)) & 0xff,
      ...enc.encodeText(language, max: 2, terminated: false),
    ]);
  }

  /// Encodes [text] as ISO-8859-1, at most [max] characters. Characters outside that set become
  /// a question mark.
  static List<int> encodeText(String text, {int max = 29, bool terminated = true}) =>
      enc.encodeText(text, max: max, terminated: terminated);
}
