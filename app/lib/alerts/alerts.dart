import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../halo_controller.dart';
import '../settings.dart';
import 'alerts_controller.dart';
import 'alerts_platform.dart';
import 'android_alerts.dart';
import 'halo_alerts_device.dart';
import 'local_notifier.dart';
import 'rain.dart';

export 'alerts_controller.dart';
export 'alerts_platform.dart';
export 'rain.dart';

/// The alerts of the running app, on Android's services. Call [AlertsController.start] on it.
AlertsController createAlerts({
  required HaloController halo,
  required KeyValueStore store,
  required PositionProvider position,
  Listenable? turnSource,
  String? Function()? nextTurnLine,
}) =>
    AlertsController(
      device: HaloAlertsDevice(halo),
      store: store,
      phone: AndroidPhonePlatform(),
      notifications: AndroidNotificationPlatform(),
      notifier: FlutterLocalNotifier(),
      weather: OpenMeteoClient(http.Client()),
      permissions: HandlerAlertPermissions(),
      position: position,
      turnSource: turnSource,
      nextTurnLine: nextTurnLine,
    );
