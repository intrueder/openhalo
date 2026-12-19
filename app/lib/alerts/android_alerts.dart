import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'alerts_platform.dart';

// The Kotlin side is AlertsChannels.kt.
const _methods = MethodChannel('io.github.intrueder.openhalo/alerts');
const _phoneStates = EventChannel('io.github.intrueder.openhalo/phone_state');
const _posted = EventChannel('io.github.intrueder.openhalo/notifications');

/// Call state from Android's telephony service. It sees calls of the phone itself; whether it
/// sees a call of a messaging app depends on that app.
class AndroidPhonePlatform implements PhonePlatform {
  @override
  Stream<CallState> callStates() => _phoneStates.receiveBroadcastStream().map((state) => switch (state) {
        'ringing' => CallState.ringing,
        'offHook' => CallState.offHook,
        _ => CallState.idle,
      });
}

/// Notifications from the app's NotificationListenerService.
class AndroidNotificationPlatform implements NotificationPlatform {
  @override
  Future<bool> accessGranted() async => await _methods.invokeMethod<bool>('notificationAccessGranted') ?? false;

  @override
  Future<void> openAccessSettings() => _methods.invokeMethod<void>('openNotificationAccessSettings');

  @override
  Future<List<InstalledApp>> launchableApps() async {
    final apps = await _methods.invokeListMethod<Map<Object?, Object?>>('launchableApps') ?? const [];
    return [
      for (final app in apps) InstalledApp(package: app['package']! as String, label: app['label']! as String),
    ]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
  }

  @override
  Stream<PostedNotification> posted() => _posted.receiveBroadcastStream().map((event) {
        final n = event as Map<Object?, Object?>;
        return PostedNotification(
          package: n['package']! as String,
          appLabel: n['label']! as String,
          
          ongoing: n['ongoing']! as bool,
          groupSummary: n['groupSummary']! as bool,
          silent: n['silent']! as bool,
        );
      });
}

class HandlerAlertPermissions implements AlertPermissions {
  // Of the phone group the manifest names READ_PHONE_STATE only, so that is all Android grants.
  @override
  Future<bool> phoneGranted() => Permission.phone.isGranted;

  @override
  Future<bool> requestPhone() async => (await Permission.phone.request()).isGranted;

  @override
  Future<bool> notificationsGranted() => Permission.notification.isGranted;

  @override
  Future<bool> requestNotifications() async => (await Permission.notification.request()).isGranted;
}
