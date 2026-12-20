/// First byte of every command, reply and event: the firmware service that handles it.
abstract final class Sh2Service {
  /// Authentication, handled by the nRF52.
  static const auth = 0;

  /// LED ring, display and front light.
  static const display = 1;
  static const sound = 2;
  static const alarm = 3;
  static const device = 4;
}

/// Second byte of a command to [Sh2Service.auth].
abstract final class Sh2AuthOp {
  static const getVersions = 0;
  static const getPeripheralPublicKey = 1;
  static const setCentralPublicKey = 2;
  static const authenticate = 3;
  static const setPassword = 4;
  static const getSerial = 5;
  static const getSeed = 6;
  static const resetPassword = 7;
}

/// Second byte of a command to [Sh2Service.display].
abstract final class Sh2DisplayOp {
  static const logo = 0;

  /// The full ring of the destination, and the red ring of "turn around".
  static const navFullRing = 1;
  static const navReroute = 2;
  static const navOff = 3;
  static const frontLight = 4;
  static const progress = 5;
  static const progressOff = 6;
  static const notification = 7;
  static const notificationOff = 8;
  static const animationOff = 14;
  static const ringBrightness = 15;
  static const frontLightSettings = 16;
  static const navTurn = 17;
  static const navPointer = 22;
  static const navPointerOff = 23;
  static const navPointerStandby = 24;
  static const alarmDemo = 25;
  static const showClock = 28;
  static const clockOff = 29;
  static const showBattery = 31;
  static const navIntro = 32;
  static const card = 35;
  static const carouselPosition = 36;
  static const touchTutorial = 37;
}

/// Second byte of a command to [Sh2Service.sound].
abstract final class Sh2SoundOp {
  static const play = 0;
  static const stop = 1;
  static const touchSounds = 2;
}

/// Second byte of a command to [Sh2Service.alarm].
abstract final class Sh2AlarmOp {
  static const report = 0;
  static const getSeed = 1;
  static const configure = 3;
}

/// Second byte of a command to [Sh2Service.device].
abstract final class Sh2DeviceOp {
  static const getState = 1;
  static const setName = 2;
  static const shutdown = 4;
  static const localization = 6;
}

/// First byte of an unsolicited message from the device.
abstract final class Sh2EventType {
  static const tap = 0;
  static const movement = 2;
  static const light = 3;
  static const battery = 4;
  static const cardRequest = 5;
}
