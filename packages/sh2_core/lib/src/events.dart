import 'dart:typed_data';

import 'opcodes.dart';

/// A message the device sends on its own.
sealed class DeviceEvent {
  const DeviceEvent();

  /// Returns null for a message this library does not know.
  static DeviceEvent? parse(Uint8List message) {
    if (message.isEmpty) return null;
    final m = message;
    switch (m[0]) {
      case Sh2EventType.tap when m.length >= 3 && m[2] >= 1 && m[2] <= 8:
        return TapEvent([for (var i = 0; i < m[2]; i++) m[1] & (1 << i) != 0]);
      case Sh2EventType.movement when m.length >= 2:
        return MovementEvent(m[1] != 0);
      case Sh2EventType.light when m.length >= 4:
        return LightEvent(settingOn: m[1] != 0, on: m[2] != 0, fromTouch: m[3] != 0);
      case Sh2EventType.battery when m.length >= 4:
        return BatteryEvent(
          percent: m[1],
          temperatureCelsius: m[2].toSigned(8),
          pluggedIn: m[3] != 0,
        );
      case Sh2EventType.cardRequest when m.length >= 2:
        return CardRequestEvent(m[1]);
    }
    return null;
  }
}

/// The rider tapped the device. [taps] holds one entry per tap: true for a long one.
class TapEvent extends DeviceEvent {
  const TapEvent(this.taps);
  final List<bool> taps;

  /// Such as "sl" for short then long.
  String get pattern => taps.map((long) => long ? 'l' : 's').join();
}

/// The bike started or stopped moving.
class MovementEvent extends DeviceEvent {
  const MovementEvent(this.moving);
  final bool moving;
}

/// The front light changed, possibly by a tap on the device.
class LightEvent extends DeviceEvent {
  const LightEvent({required this.settingOn, required this.on, required this.fromTouch});

  /// What the rider asked for; [on] can differ while the light waits for movement.
  final bool settingOn;
  final bool on;
  final bool fromTouch;
}

/// Sent about once a minute.
class BatteryEvent extends DeviceEvent {
  const BatteryEvent({
    required this.percent,
    required this.temperatureCelsius,
    required this.pluggedIn,
  });
  final int percent;
  final int temperatureCelsius;
  final bool pluggedIn;
}

/// The device shows carousel card [card] and wants its content; sent about once a second.
class CardRequestEvent extends DeviceEvent {
  const CardRequestEvent(this.card);
  final int card;
}

/// Reply to the alarm report command. Reading it resets [triggerCount] on the device.
class AlarmReport {
  const AlarmReport({required this.armed, required this.triggerCount, required this.vigilant});

  /// Parses `[OK, armed, trigger count, vigilant, mode]`; null when the reply is too short.
  static AlarmReport? parse(Uint8List reply) {
    if (reply.length < 4) return null;
    return AlarmReport(armed: reply[1] != 0, triggerCount: reply[2], vigilant: reply[3] != 0);
  }

  final bool armed;

  /// Times the alarm went off since the last report.
  final int triggerCount;
  final bool vigilant;
}
