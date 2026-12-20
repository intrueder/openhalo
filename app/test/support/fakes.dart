// Stand-ins for the parts of the app that need a radio, Android or a real device.
import 'package:openhalo/halo_link.dart';
import 'package:openhalo/halo_scan.dart';
import 'package:openhalo/permissions.dart';
import 'package:sh2_core/sh2_core.dart';
import 'package:sh2_core/simulator.dart';

/// A link to a simulated device.
class MockLink implements HaloLink {
  MockLink(this.device);
  final MockDevice device;

  @override
  Sh2Transport get transport => device;

  @override
  Future<void> disconnect() => device.reboot(keepPower: true);
}

/// A scanner with no radio behind it.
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

/// Grants what [granted] holds.
class FakePermissionGate implements PermissionGate {
  FakePermissionGate([Set<AppPermission>? granted])
    : granted = granted ?? AppPermission.values.toSet();
  final Set<AppPermission> granted;

  /// Whether [request] grants.
  bool allow = true;

  @override
  Future<bool> has(AppPermission permission) async => granted.contains(permission);

  @override
  Future<bool> request(AppPermission permission) async {
    if (allow) granted.add(permission);
    return granted.contains(permission);
  }

  @override
  Future<void> openSettings() async {}
}
