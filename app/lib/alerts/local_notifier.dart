import 'dart:isolate';
import 'dart:ui';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'alerts_platform.dart';

const _lightAction = 'toggle_light';
const _actionPort = 'openhalo.alerts.actions';
const _ongoingId = 1;
const _lowBatteryId = 2;

/// Android runs a notification button that does not open the app in an isolate of its own. All
/// it can do is tell the app's isolate, and only when that one is alive: with the app stopped,
/// the button does nothing.
@pragma('vm:entry-point')
void alertsBackgroundAction(NotificationResponse response) {
  IsolateNameServer.lookupPortByName(_actionPort)?.send(response.actionId);
}

/// Phone notifications through flutter_local_notifications.
///
/// The ongoing notification is a plain one with the ongoing flag, not that of a foreground
/// service: it does not keep the app running. When Android stops the app, the notification stays
/// until the next start.
class FlutterLocalNotifier implements LocalNotifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  final _actions = ReceivePort();

  @override
  Future<void> init({required VoidCallback onToggleLight}) async {
    IsolateNameServer.removePortNameMapping(_actionPort);
    IsolateNameServer.registerPortWithName(_actions.sendPort, _actionPort);
    _actions.listen((action) {
      if (action == _lightAction) onToggleLight();
    });
    await _plugin.initialize(
      const InitializationSettings(android: AndroidInitializationSettings('ic_stat_halo')),
      onDidReceiveNotificationResponse: (response) {
        if (response.actionId == _lightAction) onToggleLight();
      },
      onDidReceiveBackgroundNotificationResponse: alertsBackgroundAction,
    );
  }

  @override
  Future<void> showOngoing({required String title, required String body, required String actionLabel}) =>
      _plugin.show(
        _ongoingId,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'connection',
            'Connected SmartHalo',
            channelDescription: 'Shown while a SmartHalo is connected: battery, light and the next turn.',
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            autoCancel: false,
            onlyAlertOnce: true,
            playSound: false,
            enableVibration: false,
            showWhen: false,
            actions: [
              // Without the app's window: a rider presses this on the lock screen.
              AndroidNotificationAction(_lightAction, actionLabel, cancelNotification: false),
            ],
          ),
        ),
      );

  @override
  Future<void> cancelOngoing() => _plugin.cancel(_ongoingId);

  @override
  Future<void> showLowBattery({required String title, required String body}) => _plugin.show(
        _lowBatteryId,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'battery',
            'Low battery',
            channelDescription: 'When the SmartHalo needs charging.',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
      );

  @override
  Future<void> cancelLowBattery() => _plugin.cancel(_lowBatteryId);
}
