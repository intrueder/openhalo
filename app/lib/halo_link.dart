import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:sh2_core/sh2_core.dart';

/// An open BLE connection to a SmartHalo, ready for an [Sh2Session].
abstract interface class HaloLink {
  Sh2Transport get transport;
  Future<void> disconnect();
}

/// Opens a connection to the device with the given Bluetooth address.
typedef HaloConnector = Future<HaloLink> Function(String id);

/// [HaloLink] over flutter_blue_plus.
class BleHaloLink implements HaloLink, Sh2Transport {
  BleHaloLink._(this._device, this._characteristics);

  final BluetoothDevice _device;
  final Map<String, BluetoothCharacteristic> _characteristics;
  final _notifications = StreamController<Sh2Notification>();
  final _subscriptions = <StreamSubscription<Object?>>[];

  static Future<HaloLink> connect(String id) async {
    final device = BluetoothDevice.fromId(id);
    // No MTU request: the protocol uses 20-byte chunks, the default MTU carries them.
    await device.connect(timeout: const Duration(seconds: 20), mtu: null);
    try {
      final services = await device.discoverServices();
      final service = services.where((s) => s.uuid.str128.toLowerCase() == Sh2Frame.service).firstOrNull;
      if (service == null) {
        throw Sh2Exception('This device does not offer the SmartHalo 2 service');
      }
      final characteristics = {
        for (final c in service.characteristics) c.uuid.str128.toLowerCase(): c,
      };
      final link = BleHaloLink._(device, characteristics);
      await link._listen();
      return link;
    } on Object {
      await device.disconnect().catchError((Object _) {});
      rethrow;
    }
  }

  Future<void> _listen() async {
    // One stream for all characteristics keeps payload and control notifications in order.
    _subscriptions.add(FlutterBluePlus.events.onCharacteristicReceived.listen((event) {
      if (event.device.remoteId != _device.remoteId) return;
      _notifications.add(Sh2Notification(
        event.characteristic.uuid.str128.toLowerCase(),
        Uint8List.fromList(event.value),
      ));
    }));
    _subscriptions.add(_device.connectionState.listen((state) {
      if (state == BluetoothConnectionState.disconnected) _close();
    }));
    for (final uuid in Sh2Frame.notifying) {
      final characteristic = _characteristics[uuid];
      if (characteristic == null) throw Sh2Exception('The device lacks characteristic $uuid');
      await characteristic.setNotifyValue(true);
    }
  }

  void _close() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    if (!_notifications.isClosed) _notifications.close();
  }

  @override
  Sh2Transport get transport => this;

  @override
  Stream<Sh2Notification> get notifications => _notifications.stream;

  @override
  Future<void> write(String characteristic, Uint8List value) =>
      // With response: the firmware ignores writes without response.
      _characteristics[characteristic]!.write(value, withoutResponse: false);

  @override
  Future<void> disconnect() async {
    await _device.disconnect().catchError((Object _) {});
    _close();
  }
}
