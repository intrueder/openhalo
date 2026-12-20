import 'dart:typed_data';

import 'package:sh2_core/sh2_core.dart';
import 'package:test/test.dart';

/// The bytes every command builder produces. A failure here means the device would receive
/// something different.
void main() {
  test('service 0, authentication', () {
    expect(Sh2Commands.getVersions(), [0, 0]);
    expect(Sh2Commands.getPeripheralPublicKey(), [0, 1]);
    expect(Sh2Commands.setCentralPublicKey(Uint8List.fromList([9, 8, 7])), [0, 2, 9, 8, 7]);
    expect(Sh2Commands.authenticate(const [1, 2, 3]), [0, 3, 1, 2, 3]);
    expect(Sh2Commands.setPassword(const []), [0, 4]);
    expect(Sh2Commands.getSerial(2), [0, 5, 2]);
    expect(Sh2Commands.getSeed(), [0, 6]);
    expect(Sh2Commands.resetPassword(Uint8List.fromList([5, 6])), [0, 7, 5, 6]);
  });

  test('service 1, display: light, notifications, ring', () {
    expect(Sh2Commands.frontLight(on: false, onlyWhileMoving: true), [1, 4, 0, 1]);
    expect(Sh2Commands.frontLightSettings(mode: LightMode.blinking, brightness: 150), [
      1,
      16,
      1,
      100,
      0,
      0,
    ]);
    expect(Sh2Commands.frontLightUnlockBlinking(mode: LightMode.steady, brightness: 3), [
      1,
      16,
      0,
      10,
      0,
    ]);
    expect(Sh2Commands.animationOff(), [1, 14]);
    expect(Sh2Commands.ringBrightness(300), [1, 15, 255]);
    expect(
      Sh2Commands.notification(icon: NotificationIcon.horn, text: 'Hi “there”…', repeat: 200),
      [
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
        129,
        64,
        72,
        105,
        32,
        34,
        116,
        104,
        101,
        114,
        101,
        34,
        46,
        0,
      ],
    );
    expect(Sh2Commands.notificationOff(), [1, 8]);
    expect(Sh2Commands.incomingCall('Ann'), [
      1,
      7,
      143,
      219,
      198,
      143,
      219,
      0,
      0,
      100,
      1,
      0,
      0,
      100,
      0,
      0,
      60,
      0,
      65,
      110,
      110,
      0,
    ]);
    expect(Sh2Commands.rainAlert('Rain'), [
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
      82,
      97,
      105,
      110,
      0,
    ]);
    expect(Sh2Commands.errorNotification('Oops'), [
      1,
      7,
      253,
      237,
      255,
      253,
      237,
      0,
      0,
      200,
      0,
      50,
      0,
      100,
      0,
      10,
      3,
      69,
      79,
      111,
      112,
      115,
      0,
    ]);
    expect(Sh2Commands.logo(), [1, 0]);
    expect(
      Sh2Commands.showClock(
        DateTime(2026, 1, 2, 13, 45),
        duration: const Duration(seconds: 70),
        is24h: false,
      ),
      [1, 28, 13, 128, 255, 128, 45, 0, 0, 255, 255, 255, 1, 0, 0, 0],
    );
    expect(Sh2Commands.clockOff(), [1, 29]);
    expect(Sh2Commands.progress(120, period: const Duration(milliseconds: 1500)), [
      1,
      5,
      128,
      255,
      128,
      0,
      0,
      255,
      5,
      220,
      100,
      0,
    ]);
    expect(Sh2Commands.progressOff(), [1, 6]);
    expect(Sh2Commands.showBattery(), [1, 31]);
    expect(Sh2Commands.touchTutorial(), [1, 37]);
    expect(Sh2Commands.alarmDemo(AlarmDemo.siren, progress: 40), [1, 25, 4, 40]);
  });

  test('service 1, display: carousel cards', () {
    expect(Sh2Commands.cardMask(0x2fd), [1, 35, 0, 253, 2, 0, 0]);
    expect(Sh2Commands.cardClock(0x2fd, DateTime(2026, 1, 2, 7, 5), is24h: false), [
      1,
      35,
      6,
      253,
      2,
      0,
      0,
      7,
      0,
      0,
      220,
      5,
      143,
      219,
      198,
      19,
      136,
      1,
      1,
      1,
      0,
    ]);
    expect(Sh2Commands.cardBattery(0x200), [1, 35, 9, 0, 2, 0, 0]);
    expect(Sh2Commands.cardSpeed(0x10, 25.4, metric: false), [1, 35, 4, 16, 0, 0, 0, 64, 16, 1]);
    expect(Sh2Commands.cardSpeed(0x10, 3), [1, 35, 4, 16, 0, 0, 0, 0, 0, 0]);
    expect(Sh2Commands.cardDistance(0x04, 1234, metric: false), [
      1,
      35,
      2,
      4,
      0,
      0,
      0,
      128,
      0,
      15,
      209,
    ]);
    expect(Sh2Commands.cardTime(0x08, const Duration(hours: 1, minutes: 2, seconds: 3)), [
      1,
      35,
      3,
      8,
      0,
      0,
      0,
      14,
      139,
    ]);
    expect(Sh2Commands.cardAverageSpeed(0x80, averageKmh: 0, currentKmh: 21.5), [
      1,
      35,
      7,
      128,
      0,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
      0,
      83,
      252,
      38,
      234,
      249,
      0,
      0,
      255,
      67,
      255,
      255,
    ]);
    expect(Sh2Commands.cardGoal(0x02, 55), [
      1,
      35,
      1,
      2,
      0,
      0,
      0,
      128,
      255,
      128,
      0,
      0,
      255,
      7,
      208,
      55,
      1,
    ]);
  });

  test('service 1, display: navigation', () {
    expect(Sh2Commands.navIntro('Home'), [1, 32, 2, 72, 111, 109, 101, 0]);
    expect(Sh2Commands.carouselPosition(3, 0x2fd), [1, 36, 3, 253, 2, 0, 0]);
    expect(Sh2Commands.navCard(distance: 250, angle: -90, text: 'Main St'), [
      1,
      35,
      0,
      253,
      2,
      0,
      0,
      0,
      0,
      0,
      250,
      255,
      166,
      0,
      0,
      220,
      77,
      97,
      105,
      110,
      32,
      83,
      116,
      0,
    ]);
    expect(
      Sh2Commands.navTurn(
        angle: 45,
        progress: 80,
        distance: 120,
        text: 'Elm',
        nextAngle: -135,
        nextProgress: 10,
        nextDistance: 300,
        returning: true,
        metric: false,
      ),
      [
        1,
        17,
        67,
        255,
        255,
        0,
        45,
        208,
        67,
        255,
        255,
        255,
        121,
        10,
        128,
        0,
        1,
        138,
        128,
        0,
        3,
        216,
        69,
        108,
        109,
        0,
      ],
    );
    expect(Sh2Commands.navDestination(progress: 90, distance: 40, text: 'Café'), [
      1,
      1,
      67,
      255,
      255,
      0,
      90,
      0,
      0,
      0,
      40,
      67,
      97,
      102,
      233,
      0,
    ]);
    expect(Sh2Commands.navPointer(angle: 200, distance: 75, text: 'Back'), [
      1,
      22,
      30,
      255,
      255,
      0,
      200,
      0,
      0,
      0,
      75,
      66,
      97,
      99,
      107,
      0,
    ]);
    expect(Sh2Commands.navPointerStandby(distance: 10, text: 'Wait', metric: false), [
      1,
      24,
      30,
      255,
      255,
      128,
      0,
      0,
      33,
      87,
      97,
      105,
      116,
      0,
    ]);
    expect(Sh2Commands.navTurnAround(distance: -5, text: 'U'), [
      1,
      1,
      253,
      237,
      255,
      8,
      0,
      0,
      0,
      0,
      0,
      85,
      0,
    ]);
    expect(Sh2Commands.navReroute(), [1, 2]);
    expect(Sh2Commands.navPointerOff(), [1, 23]);
    expect(Sh2Commands.navOff(), [1, 3]);
  });

  test('service 2, sound', () {
    expect(Sh2Commands.playSound(Sh2Commands.hornTrack, volume: 120, repeat: 2), [
      2,
      0,
      100,
      2,
      1,
      210,
      0,
      250,
      0,
      0,
      0,
      100,
      1,
      210,
      1,
      244,
      0,
      0,
      0,
      0,
    ]);
    expect(Sh2Commands.stopSound(), [2, 1]);
    expect(Sh2Commands.touchSounds(on: true), [2, 2, 40, 1]);
    expect(Sh2Commands.infoTrack, [1, 5, 0, 88, 1, 93, 0, 99, 1, 73, 0, 57]);
    expect(Sh2Commands.turnAheadTrack, [1, 37, 0, 64, 1, 135, 0, 86]);
    expect(Sh2Commands.wrongWayTrack, [1, 184, 0, 150, 1, 74, 0, 250]);
    expect(Sh2Commands.callTrack, [
      1,
      210,
      0,
      80,
      1,
      113,
      0,
      80,
      1,
      210,
      0,
      80,
      1,
      113,
      0,
      80,
      1,
      210,
      0,
      80,
      1,
      113,
      0,
      80,
      1,
      210,
      0,
      80,
      1,
      113,
      0,
      80,
      0,
      0,
      3,
      232,
    ]);
    expect(Sh2Commands.arrivalTrack, [1, 5, 0, 81, 1, 73, 0, 107, 1, 135, 0, 105, 2, 11, 0, 195]);
  });

  test('service 3, alarm', () {
    expect(Sh2Commands.alarmReport(), [3, 0]);
    expect(Sh2Commands.alarmGetSeed(), [3, 1]);
    expect(
      Sh2Commands.alarmConfigure(
        seed: Uint8List.fromList([1, 2, 3, 4, 5]),
        tapCode: TapCode.parse('SLLS'),
        armed: true,
        vigilant: true,
      ),
      [3, 3, 1, 2, 3, 4, 6, 4, 1, 1],
    );
  });

  test('service 4, device', () {
    expect(Sh2Commands.getState(), [4, 1]);
    expect(Sh2Commands.setName('My Halo'), [4, 2, 77, 121, 32, 72, 97, 108, 111]);
    expect(Sh2Commands.shutdown(), [4, 4]);
    expect(Sh2Commands.localization(DateTime.utc(2026, 3, 4, 5, 6, 7), 'fr'), [
      4,
      6,
      191,
      189,
      167,
      105,
      0,
      0,
      0,
      0,
      102,
      114,
    ]);
  });

  test('text is cut at 29 characters and terminated', () {
    expect(Sh2Commands.encodeText('x' * 40), [
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      120,
      0,
    ]);
  });

  test('the shared sound tracks cannot be changed', () {
    expect(() => Sh2Commands.hornTrack[0] = 0, throwsUnsupportedError);
    expect(() => Sh2Commands.callTrack.add(0), throwsUnsupportedError);
  });
}
