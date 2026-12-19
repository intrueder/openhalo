import 'package:permission_handler/permission_handler.dart';

/// What the app asks the phone for, one per step of the walkthrough.
enum AppPermission { bluetooth, location, notifications, phone }

/// Reads and requests the phone's permissions.
abstract interface class PermissionGate {
  Future<bool> has(AppPermission permission);

  /// Shows the system dialog. Returns whether the permission is granted afterwards.
  Future<bool> request(AppPermission permission);

  /// Opens the app's page in the system settings, for a permission the system no longer asks for.
  Future<void> openSettings();
}

class SystemPermissionGate implements PermissionGate {
  static List<Permission> _of(AppPermission permission) => switch (permission) {
        AppPermission.bluetooth => [Permission.bluetoothScan, Permission.bluetoothConnect],
        AppPermission.location => [Permission.locationWhenInUse],
        AppPermission.notifications => [Permission.notification],
        AppPermission.phone => [Permission.phone],
      };

  @override
  Future<bool> has(AppPermission permission) async {
    for (final p in _of(permission)) {
      if (!await p.isGranted) return false;
    }
    return true;
  }

  @override
  Future<bool> request(AppPermission permission) async {
    final result = await _of(permission).request();
    return result.values.every((status) => status.isGranted);
  }

  @override
  Future<void> openSettings() => openAppSettings();
}

/// Grants what [granted] holds; for tests, screenshots and the demo mode.
class FakePermissionGate implements PermissionGate {
  FakePermissionGate([Set<AppPermission>? granted]) : granted = granted ?? AppPermission.values.toSet();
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
