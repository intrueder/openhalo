import 'dart:typed_data';

import 'package:sh2_core/sh2_core.dart';
import 'package:test/test.dart';

/// The bytes every command builder of services 0, 2, 3 and 4 produces, and the limits on text and
/// sounds. A failure here means the device would receive something different.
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
