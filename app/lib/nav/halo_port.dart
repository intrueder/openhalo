import 'package:flutter/foundation.dart';

import '../halo/halo_connection.dart' show HaloPhase;
import '../halo/halo_controller.dart';

/// The little that rides need from the device: whether it listens, what it asks, and a way to
/// draw on it. Narrow so that guidance can be tested, and can run, without a device.
abstract interface class HaloPort {
  /// Whether commands reach the device right now.
  bool get ready;
  int? get batteryPercent;

  /// Notifies when [ready] or [batteryPercent] may have changed.
  Listenable get changes;

  /// Unsolicited messages from the device.
  Stream<Uint8List> get events;

  /// Sends display commands in order. Does nothing while not [ready].
  Future<void> send(Iterable<Uint8List> commands);
}

/// The connected SmartHalo.
class ControllerPort implements HaloPort {
  ControllerPort(this.halo);

  final HaloController halo;

  @override
  bool get ready => halo.phase == HaloPhase.ready;

  @override
  int? get batteryPercent => halo.state?.batteryPercent;

  @override
  Listenable get changes => halo;

  @override
  Stream<Uint8List> get events => halo.deviceEvents;

  @override
  Future<void> send(Iterable<Uint8List> commands) => halo.sendCommands(commands);
}
