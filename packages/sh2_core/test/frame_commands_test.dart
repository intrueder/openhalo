import 'dart:typed_data';

import 'package:sh2_core/sh2_core.dart';
import 'package:test/test.dart';

void main() {
  test('a cleartext message is split into 20-byte chunks', () {
    final message = Uint8List.fromList(List.generate(66, (i) => i));
    final frame = Sh2Frame.encode(message);
    expect(frame.chunks.map((c) => c.length), [20, 20, 20, 6]);
    expect(frame.control, [66, 0]);
    expect(Sh2Frame.decode(frame.control, frame.chunks), message);
  });

  test('an encrypted message round-trips and is flagged', () {
    final keys = LinkKeys(Sh2Crypto.randomBytes(16), Sh2Crypto.randomBytes(16));
    final message = Uint8List.fromList([0, 3, 65, 66, 67]);
    final frame = Sh2Frame.encode(message, keys);
    expect(frame.control, [16, 1]);
    expect(Sh2Frame.decode(frame.control, [...frame.chunks, null, null, null], keys), message);
  });

  test('79 bytes is the longest encrypted command', () {
    final keys = LinkKeys(Sh2Crypto.randomBytes(16), Sh2Crypto.randomBytes(16));
    expect(Sh2Frame.encode(Uint8List(Sh2Frame.maxEncryptedPlaintext), keys).control[0], 80);
    expect(() => Sh2Frame.encode(Uint8List(80), keys), throwsA(isA<Sh2Exception>()));
    expect(() => Sh2Frame.encode(Uint8List(81)), throwsA(isA<Sh2Exception>()));
  });

  test('decode rejects a short payload and an encrypted frame without keys', () {
    expect(
      () => Sh2Frame.decode(Uint8List.fromList([30, 0]), [Uint8List(20), null, null, null]),
      throwsA(isA<Sh2Exception>()),
    );
    expect(
      () => Sh2Frame.decode(Uint8List.fromList([16, 1]), [Uint8List(16), null, null, null]),
      throwsA(isA<Sh2Exception>()),
    );
  });

  test('command layouts', () {
    expect(Sh2Commands.frontLight(on: true), [1, 4, 1, 0]);
    expect(Sh2Commands.frontLightSettings(mode: LightMode.blinking, brightness: 150), [
      1,
      16,
      1,
      100,
      0,
      0,
    ]);
    expect(Sh2Commands.frontLightSettings(mode: LightMode.steady, brightness: 3, silent: true), [
      1,
      16,
      0,
      10,
      0,
      1,
    ]);
    expect(Sh2Commands.frontLightUnlockBlinking(mode: LightMode.blinking, brightness: 60), [
      1,
      16,
      1,
      60,
      0,
    ]);
    expect(Sh2Commands.playSound(Sh2Commands.hornTrack, volume: 200), [
      2, 0, 100, 0, 0x01, 0xd2, 0x00, 0xfa, 0, 0, 0, 0x64, 0x01, 0xd2, 0x01, 0xf4, 0, 0, 0, 0, //
    ]);
    expect(
      Sh2Commands.alarmConfigure(
        seed: Uint8List.fromList([1, 2, 3, 4]),
        tapCode: TapCode.parse('SLL'),
        armed: true,
      ),
      [3, 3, 1, 2, 3, 4, 0x06, 3, 1, 0],
    );
    expect(
      Sh2Commands.localization(DateTime.fromMillisecondsSinceEpoch(0x0102030405 * 1000), 'en'),
      [4, 6, 5, 4, 3, 2, 1, 0, 0, 0, 0x65, 0x6e],
    );
  });

  test('notification layout and text limits', () {
    final n = Sh2Commands.notification(
      icon: NotificationIcon.storm,
      text: 'Rain in 10 min',
      color: const HaloColor(170, 220, 255),
      repeat: 10,
    );
    expect(n.sublist(0, 18), [
      1,
      7,
      170,
      220,
      255,
      170,
      220,
      0,
      0,
      200,
      0,
      50,
      0,
      100,
      0,
      10,
      10,
      32,
    ]);
    expect(n.last, 0);
    final long = Sh2Commands.notification(
      icon: NotificationIcon.message,
      text: 'é€' * 40,
      repeat: 500,
    );
    expect(long.length, 18 + 29 + 1);
    expect(long.length, lessThanOrEqualTo(Sh2Frame.maxEncryptedPlaintext));
    expect(long[16], 129);
    expect(long.sublist(18, 20), [0xe9, 0x3f], reason: 'Latin-1 kept, others replaced by ?');
  });

  test('typographic punctuation becomes its Latin-1 equivalent', () {
    expect(
      String.fromCharCodes(
        Sh2Commands.encodeText('Bundeshaus \u2013 Caf\u00e9 d\u2019Or', terminated: false),
      ),
      'Bundeshaus - Caf\u00e9 d\'Or',
    );
  });

  test('tap codes', () {
    expect(TapCode.parse('slsls').toString(), 'SLSLS');
    expect(TapCode.parse('slsls').bits, 0x0a);
    expect(() => TapCode.parse('SLX'), throwsFormatException);
    expect(() => TapCode.parse('SSSSSSSSS'), throwsFormatException);
  });

  test('device state', () {
    final s = DeviceState.parse(Uint8List.fromList([0, 87, 1, 0, 0, 1, 1, 0xfb, 1, 0]))!;
    expect(
      (s.batteryPercent, s.charging, s.lightOn, s.temperatureCelsius, s.pluggedIn),
      (87, true, true, -5, true),
    );
    expect(DeviceState.parse(Uint8List(3)), isNull);
  });

  test('display, card and call commands', () {
    expect(Sh2Commands.alarmDemo(AlarmDemo.warning, progress: 30), [1, 25, 3, 30]);
    expect(Sh2Commands.showClock(DateTime(2026, 1, 1, 9, 41)), [
      1,
      28,
      9,
      128,
      255,
      128,
      41,
      0,
      0,
      255,
      0x13,
      0x88,
      1,
      0,
      0,
      1,
    ]);
    expect(Sh2Commands.cardMask(0x02fd), [1, 35, 0, 0xfd, 0x02, 0, 0]);
    expect(Sh2Commands.cardSpeed(0x10, 3), [1, 35, 4, 0x10, 0, 0, 0, 0, 0, 0]);
    expect(Sh2Commands.cardSpeed(0x10, 20), [1, 35, 4, 0x10, 0, 0, 0, 50, 20, 0]);
    expect(Sh2Commands.cardTime(4, const Duration(minutes: 5)), [1, 35, 3, 4, 0, 0, 0, 0x01, 0x2c]);
    expect(Sh2Commands.cardDistance(4, 1234), [1, 35, 2, 4, 0, 0, 0, 0, 0, 0x04, 0xd2]);
    final average = Sh2Commands.cardAverageSpeed(0x80, averageKmh: 0, currentKmh: 12);
    expect(average.sublist(7, 11), [0, 0, 0, 1], reason: 'the device divides by the average');
    final call = Sh2Commands.incomingCall('Anna');
    expect(call.sublist(0, 5), [1, 7, 143, 219, 198]);
    expect(call.sublist(16, 18), [60, 0]);
    expect(Sh2Commands.callTrack.length, 36);
    expect(Sh2Commands.navTurnAround(distance: 40, text: 'Turn around').sublist(0, 7), [
      1,
      1,
      253,
      237,
      255,
      8,
      0,
    ]);
  });

  test('device events', () {
    final tap = DeviceEvent.parse(Uint8List.fromList([0, 0x02, 2])) as TapEvent;
    expect(tap.pattern, 'sl');
    expect(
      DeviceEvent.parse(Uint8List.fromList([3, 1, 0, 1])),
      isA<LightEvent>().having((e) => e.on, 'on', false),
    );
    expect(
      DeviceEvent.parse(Uint8List.fromList([4, 55, 0xfe, 0])),
      isA<BatteryEvent>().having((e) => e.temperatureCelsius, 't', -2),
    );
    expect((DeviceEvent.parse(Uint8List.fromList([5, 4])) as CardRequestEvent).card, 4);
    expect(DeviceEvent.parse(Uint8List.fromList([9, 9])), isNull);
    expect(AlarmReport.parse(Uint8List.fromList([0, 1, 3, 1, 0]))!.triggerCount, 3);
  });
}
