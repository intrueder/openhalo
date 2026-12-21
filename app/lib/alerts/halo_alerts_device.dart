import 'package:flutter/foundation.dart';

import '../halo/halo_connection.dart' show HaloPhase;
import '../halo/halo_controller.dart';
import 'alerts_platform.dart';

/// The connected SmartHalo, as the alerts see it.
class HaloAlertsDevice implements AlertsDevice {
  HaloAlertsDevice(this.halo);

  final HaloController halo;

  @override
  bool get connected => halo.phase == HaloPhase.ready;

  @override
  String get name => halo.saved?.name ?? 'SmartHalo';

  @override
  int? get batteryPercent => halo.state?.batteryPercent;

  @override
  bool get lightOn => halo.lightOn;

  @override
  Stream<Uint8List> get events => halo.deviceEvents;

  @override
  Future<void> send(Iterable<Uint8List> commands) => halo.sendCommands(commands);

  @override
  Future<void> setLight(bool on) => halo.setLight(on);

  @override
  void addListener(VoidCallback listener) => halo.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => halo.removeListener(listener);
}
