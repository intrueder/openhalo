import 'dart:typed_data';

/// Reply to the device state command.
class DeviceState {
  DeviceState({
    required this.batteryPercent,
    required this.charging,
    required this.lightOn,
    required this.temperatureCelsius,
    required this.pluggedIn,
  });

  /// Parses `[OK, battery, charging, 0, 0, light ready, light on, temperature, plugged in, 0]`.
  /// Returns null when the reply is too short.
  static DeviceState? parse(Uint8List reply) {
    if (reply.length < 9) return null;
    return DeviceState(
      batteryPercent: reply[1],
      charging: reply[2] != 0,
      lightOn: reply[6] != 0,
      temperatureCelsius: reply[7].toSigned(8),
      pluggedIn: reply[8] != 0,
    );
  }

  final int batteryPercent;
  final bool charging;
  final bool lightOn;
  final int temperatureCelsius;
  final bool pluggedIn;

  DeviceState copyWith({
    int? batteryPercent,
    bool? charging,
    bool? lightOn,
    int? temperatureCelsius,
    bool? pluggedIn,
  }) => DeviceState(
    batteryPercent: batteryPercent ?? this.batteryPercent,
    charging: charging ?? this.charging,
    lightOn: lightOn ?? this.lightOn,
    temperatureCelsius: temperatureCelsius ?? this.temperatureCelsius,
    pluggedIn: pluggedIn ?? this.pluggedIn,
  );
}
