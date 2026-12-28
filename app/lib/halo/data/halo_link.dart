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

/// A connection that failed, in words for the rider; [detail] is what Android said, for the log.
class HaloLinkException extends Sh2LinkException {
  HaloLinkException(super.message, {required this.detail});
  final String detail;

  /// Android's GATT codes for "the device did not answer": 8 (link supervision timeout),
  /// 62 (failed to establish), 133 (GATT_ERROR, often a busy or sleeping device), 147
  /// (GATT_CONNECTION_TIMEOUT).
  static const unreachableCodes = {8, 62, 133, 147};

  static const unreachable =
      "Couldn't reach your halo. Make sure it is awake and nearby, and that no other app is connected to it.";

  factory HaloLinkException.from(FlutterBluePlusException e) {
    final words = '${e.description}'.toLowerCase();
    final android = e.platform == ErrorPlatform.android;
    final timedOut =
        (e.platform == ErrorPlatform.fbp && e.code == FbpErrorCode.timeout.index) ||
        words.contains('timeout') ||
        words.contains('timed out');
    final message = (android && unreachableCodes.contains(e.code)) || timedOut
        ? unreachable
        : "Couldn't connect to your halo (Bluetooth error ${e.code}).";
    return HaloLinkException(message, detail: e.toString());
  }
}

/// [HaloLink] over flutter_blue_plus.
class BleHaloLink implements HaloLink, Sh2Transport {
  BleHaloLink._(this._device, this._characteristics);

  final BluetoothDevice _device;
  final Map<String, BluetoothCharacteristic> _characteristics;
  final _notifications = StreamController<Sh2Notification>();
  final _subscriptions = <StreamSubscription<Object?>>[];

  static Future<HaloLink> connect(String id) async {
    // Right after launch the adapter's state is still unknown; a connection asked for then
    // tends to time out. Wait for it to report "on".
    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
      try {
        await FlutterBluePlus.adapterState
            .firstWhere((state) => state == BluetoothAdapterState.on)
            .timeout(const Duration(seconds: 5));
      } on TimeoutException {
        throw HaloLinkException(
          'Bluetooth is off.',
          detail: 'adapter ${FlutterBluePlus.adapterStateNow.name}',
        );
      }
    }
    final device = BluetoothDevice.fromId(id);
    try {
      // No MTU request: the protocol uses 20-byte chunks, the default MTU carries them.
      await device.connect(timeout: const Duration(seconds: 20), mtu: null);
    } on FlutterBluePlusException catch (e) {
      throw HaloLinkException.from(e);
    }
    BleHaloLink? link;
    try {
      final services = await device.discoverServices();
      final service = services
          .where((s) => s.uuid.str128.toLowerCase() == Sh2Frame.service)
          .firstOrNull;
      if (service == null) {
        throw Sh2LinkException('This device does not offer the SmartHalo 2 service');
      }
      final characteristics = {
        for (final c in service.characteristics) c.uuid.str128.toLowerCase(): c,
      };
      link = BleHaloLink._(device, characteristics);
      await link._listen();
      return link;
    } on FlutterBluePlusException catch (e) {
      // Closed here too: the disconnect event that would close it may never come.
      link?._close();
      await device.disconnect().catchError((Object _) {});
      throw HaloLinkException.from(e);
    } on Object {
      link?._close();
      await device.disconnect().catchError((Object _) {});
      rethrow;
    }
  }

  Future<void> _listen() async {
    // One stream for all characteristics keeps payload and control notifications in order.
    _subscriptions.add(
      FlutterBluePlus.events.onCharacteristicReceived.listen((event) {
        if (event.device.remoteId != _device.remoteId) return;
        _notifications.add(
          Sh2Notification(
            event.characteristic.uuid.str128.toLowerCase(),
            Uint8List.fromList(event.value),
          ),
        );
      }),
    );
    _subscriptions.add(
      _device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) _close();
      }),
    );
    for (final uuid in Sh2Frame.notifying) {
      final characteristic = _characteristics[uuid];
      if (characteristic == null) throw Sh2LinkException('The device lacks characteristic $uuid');
      await characteristic.setNotifyValue(true);
    }
  }

  void _close() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    if (!_notifications.isClosed) unawaited(_notifications.close());
  }

  @override
  Sh2Transport get transport => this;

  @override
  Stream<Sh2Notification> get notifications => _notifications.stream;

  @override
  Future<void> write(String characteristic, Uint8List value) {
    final target = _characteristics[characteristic];
    if (target == null) {
      return Future.error(Sh2LinkException('The device lacks characteristic $characteristic'));
    }
    // With response: the firmware ignores writes without response.
    return target.write(value, withoutResponse: false);
  }

  @override
  Future<void> disconnect() async {
    await _device.disconnect().catchError((Object _) {});
    _close();
  }
}
