import 'package:flutter/foundation.dart';

import 'rain.dart';

/// What the alerts need from the SmartHalo. Notifies when any getter changes.
abstract interface class AlertsDevice implements Listenable {
  /// Paired, authenticated and able to take commands.
  bool get connected;
  String get name;

  /// Null until the device reported it.
  int? get batteryPercent;
  bool get lightOn;

  /// Unsolicited messages of the connected device, for `DeviceEvent.parse`.
  Stream<Uint8List> get events;

  /// Sends display and sound commands in order. Does nothing while not connected.
  Future<void> send(Iterable<Uint8List> commands);
  Future<void> setLight(bool on);
}

enum CallState { idle, ringing, offHook }

/// The phone's call state. Listening needs the phone-state permission; without it the stream
/// ends with an error.
abstract interface class PhonePlatform {
  /// Starts with the current state, so a call that already rings is seen.
  Stream<CallState> callStates();
}

/// A notification another app posted, without its body text.
class PostedNotification {
  const PostedNotification({
    required this.package,
    required this.appLabel,
    this.ongoing = false,
    this.groupSummary = false,
    this.silent = false,
  });

  final String package;
  final String appLabel;

  /// A notification the user cannot swipe away, such as a music player or a download.
  final bool ongoing;

  /// The header Android puts above several notifications of one app; its children come separately.
  final bool groupSummary;

  /// Posted on a channel that makes no sound: the phone itself would not alert the user.
  final bool silent;
}

class InstalledApp {
  const InstalledApp({required this.package, required this.label});
  final String package;
  final String label;
}

/// Android's notification-listener access and what comes through it.
abstract interface class NotificationPlatform {
  Future<bool> accessGranted();

  /// Opens Android's settings page; the user switches the app on there and comes back.
  Future<void> openAccessSettings();

  /// Apps with a launcher icon, sorted by label, without this app.
  Future<List<InstalledApp>> launchableApps();

  /// Every notification posted while access is granted and someone listens.
  Stream<PostedNotification> posted();
}

/// Runtime permissions the alerts ask for.
abstract interface class AlertPermissions {
  Future<bool> phoneGranted();
  Future<bool> requestPhone();
  Future<bool> notificationsGranted();
  Future<bool> requestNotifications();
}

/// Notifications this app shows on the phone.
abstract interface class LocalNotifier {
  /// [onToggleLight] runs when the user presses the action of the ongoing notification.
  Future<void> init({required VoidCallback onToggleLight});

  /// Shows or updates the one ongoing notification. [actionLabel] is its only button.
  Future<void> showOngoing({
    required String title,
    required String body,
    required String actionLabel,
  });
  Future<void> cancelOngoing();
  Future<void> showLowBattery({required String title, required String body});
  Future<void> cancelLowBattery();
}

abstract interface class WeatherClient {
  /// Null when the forecast could not be fetched or read.
  Future<RainForecast?> forecast({required double latitude, required double longitude});
}

/// The rider's position, or null when there is none (no permission, no fix).
typedef PositionProvider = Future<({double latitude, double longitude})?> Function();
