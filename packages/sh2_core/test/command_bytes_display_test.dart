import 'dart:typed_data';

import 'package:sh2_core/sh2_core.dart';
import 'package:test/test.dart';

/// The bytes of the display commands of service 1: light, notifications, the ring and the
/// carousel cards. A failure here means the device would receive something different.
void main() {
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
}
