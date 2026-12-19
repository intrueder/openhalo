import 'dart:typed_data';

/// A value notified by one characteristic.
class Sh2Notification {
  Sh2Notification(this.characteristic, this.value);

  /// Lower-case 128-bit UUID.
  final String characteristic;
  final Uint8List value;
}

/// The BLE link to one SmartHalo 2, as the protocol needs it. The app implements it over a BLE
/// library; tests implement it with a simulated device.
abstract interface class Sh2Transport {
  /// Writes a characteristic WITH response. The firmware drops writes without response.
  Future<void> write(String characteristic, Uint8List value);

  /// Notifications of all ten characteristics, in the order they arrived. The stream closes when
  /// the link drops.
  Stream<Sh2Notification> get notifications;
}
