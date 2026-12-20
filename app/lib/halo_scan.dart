import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:sh2_core/sh2_core.dart';

/// A SmartHalo seen while scanning.
class FoundHalo {
  const FoundHalo({required this.id, required this.name, required this.rssi});

  /// Bluetooth address.
  final String id;
  final String name;

  /// Signal strength in dBm; closer to zero is stronger.
  final int rssi;
}

enum BluetoothAvailability { unknown, on, off, denied, unsupported }

/// Finds SmartHalo devices nearby.
abstract class HaloScanner extends ChangeNotifier {
  BluetoothAvailability get bluetooth;
  bool get scanning;

  /// Devices seen in the current or last scan, strongest signal first.
  List<FoundHalo> get found;

  /// Why the last scan could not start; null otherwise.
  String? get problem;

  /// Scans for up to [timeout]. Completes when the scan has ended.
  Future<void> scan({Duration timeout = const Duration(seconds: 15)});
  Future<void> stop();

  /// Asks the system to switch Bluetooth on.
  Future<void> turnOn();
}

/// [HaloScanner] over flutter_blue_plus.
class BleHaloScanner extends HaloScanner {
  BleHaloScanner() {
    _subscriptions
      ..add(
        FlutterBluePlus.adapterState.listen((state) {
          _bluetooth = switch (state) {
            BluetoothAdapterState.on => BluetoothAvailability.on,
            BluetoothAdapterState.off ||
            BluetoothAdapterState.turningOff => BluetoothAvailability.off,
            BluetoothAdapterState.unauthorized => BluetoothAvailability.denied,
            BluetoothAdapterState.unavailable => BluetoothAvailability.unsupported,
            _ => BluetoothAvailability.unknown,
          };
          notifyListeners();
        }),
      )
      ..add(
        FlutterBluePlus.onScanResults.listen((results) {
          _found = [
            for (final r in results)
              FoundHalo(
                id: r.device.remoteId.str,
                name: r.device.platformName.isEmpty ? 'SmartHalo' : r.device.platformName,
                rssi: r.rssi,
              ),
          ]..sort((a, b) => b.rssi.compareTo(a.rssi));
          notifyListeners();
        }),
      )
      ..add(
        FlutterBluePlus.isScanning.listen((scanning) {
          _scanning = scanning;
          notifyListeners();
        }),
      );
  }

  final _subscriptions = <StreamSubscription<Object?>>[];
  BluetoothAvailability _bluetooth = BluetoothAvailability.unknown;
  List<FoundHalo> _found = const [];
  bool _scanning = false;
  String? _problem;

  @override
  BluetoothAvailability get bluetooth => _bluetooth;

  @override
  bool get scanning => _scanning;

  @override
  List<FoundHalo> get found => _found;

  @override
  String? get problem => _problem;

  @override
  Future<void> scan({Duration timeout = const Duration(seconds: 15)}) async {
    _problem = null;
    _found = const [];
    notifyListeners();
    try {
      await FlutterBluePlus.startScan(
        // Either filter matches: the 16-bit "SH" service or the manufacturer id.
        withServices: [Guid(Sh2Frame.advertisedService)],
        withMsd: [MsdFilter(Sh2Frame.manufacturerId)],
        timeout: timeout,
      );
      await FlutterBluePlus.isScanning.where((scanning) => !scanning).first;
    } on Object catch (e) {
      _problem = 'Could not search: $e';
      notifyListeners();
    }
  }

  @override
  Future<void> stop() => FlutterBluePlus.stopScan();

  @override
  Future<void> turnOn() async {
    try {
      await FlutterBluePlus.turnOn();
    } on Object {
      // The user declined, or the system does not allow it; the screen keeps saying it is off.
    }
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(FlutterBluePlus.stopScan());
    super.dispose();
  }
}

/// A scanner with no radio behind it: for the demo mode, tests and screenshots.
class FakeHaloScanner extends HaloScanner {
  FakeHaloScanner({
    this.results = const [],
    BluetoothAvailability bluetooth = BluetoothAvailability.on,
  }) : _bluetooth = bluetooth;

  /// What a scan finds.
  List<FoundHalo> results;
  BluetoothAvailability _bluetooth;
  List<FoundHalo> _found = const [];
  bool _scanning = false;

  /// When set, [scan] stays in the scanning state until [stop].
  bool hold = false;

  set bluetooth(BluetoothAvailability value) {
    _bluetooth = value;
    notifyListeners();
  }

  @override
  BluetoothAvailability get bluetooth => _bluetooth;

  @override
  bool get scanning => _scanning;

  @override
  List<FoundHalo> get found => _found;

  @override
  String? get problem => null;

  @override
  Future<void> scan({Duration timeout = const Duration(seconds: 15)}) async {
    _found = const [];
    _scanning = true;
    notifyListeners();
    if (hold) return;
    _found = results;
    _scanning = false;
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    _scanning = false;
    notifyListeners();
  }

  @override
  Future<void> turnOn() async => bluetooth = BluetoothAvailability.on;
}
