import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sh2_core/sh2_core.dart';
import 'package:sh2_core/simulator.dart';

import 'halo/halo_command.dart';
import 'halo/halo_connection.dart';
import 'halo/halo_device.dart';
import 'halo/halo_log.dart';
import 'halo/tap_shortcuts.dart';
import 'halo_link.dart';
import 'halo_store.dart';
import 'settings.dart';

export 'halo/halo_command.dart';
export 'halo/halo_connection.dart' show HaloPhase;
export 'halo/halo_log.dart' show LogEntry, LogKind, logLine, logText, logTime;
export 'halo/tap_shortcuts.dart' show HaloAction;

/// One SmartHalo 2 as the screens see it: pairing, connection, commands, readings and the live
/// log. It passes everything on to the parts that do the work: [HaloConnection] (pairing,
/// recovery, automatic attempts), [HaloDevice] (commands, readings, events), [HaloLog] and
/// [TapShortcuts]; it only adds the change notifications.
class HaloController extends ChangeNotifier {
  HaloController({
    required HaloStore store,
    required HaloConnector connector,
    AppSettings? settings,
    bool autoReconnect = false,
    List<Duration> retryDelays = const [
      Duration(milliseconds: 500),
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 30),
    ],
    Duration rebootPoll = const Duration(seconds: 30),
    int launchQuietAttempts = 3,
    DateTime Function()? clock,
  }) : settings = settings ?? AppSettings(MemoryStore()),
       _log = HaloLog(clock: clock) {
    _shortcuts = TapShortcuts(this.settings);
    _device = HaloDevice(
      log: _log,
      settings: this.settings,
      shortcuts: _shortcuts,
      savedHalo: () => _connection.saved,
      keepHalo: (halo) => _connection.keep(halo),
      onChanged: notifyListeners,
      onResult: (what, failure) => _connection.report(what, failure),
      onLinkLost: () => unawaited(_connection.linkLost()),
      clock: clock,
    );
    _connection = HaloConnection(
      store: store,
      connector: connector,
      device: _device,
      log: _log,
      onChanged: notifyListeners,
      autoReconnect: autoReconnect,
      retryDelays: retryDelays,
      rebootPoll: rebootPoll,
      launchQuietAttempts: launchQuietAttempts,
    );
  }

  final AppSettings settings;
  final HaloLog _log;
  late final TapShortcuts _shortcuts;
  late final HaloDevice _device;
  late final HaloConnection _connection;
  Future<void> Function()? _lastAttempt;
  bool _disposed = false;

  // The connection, from [HaloConnection].

  HaloStore get store => _connection.store;

  /// Whether the app connects again by itself: at launch, after the link drops, and while it
  /// waits for a device to restart during recovery.
  bool get autoReconnect => _connection.autoReconnect;
  HaloPhase get phase => _connection.phase;
  SavedHalo? get saved => _connection.saved;

  /// Last failure, in words for the user.
  String? get error => _connection.error;

  /// Set when the device answered a command with a refusal: that command.
  HaloCommand? get refused => _connection.refused;

  /// How far the current connection attempt is: 1/3 once the link is up, 2/3 after the key
  /// exchange, 1 once the device accepted the password.
  double get connectProgress => _connection.connectProgress;

  /// An automatic attempt is running or scheduled.
  bool get retrying => _connection.retrying;

  /// The device was paired, or came back from recovery, a moment ago. The UI celebrates, then
  /// calls [acknowledgePaired].
  bool get justPaired => _connection.justPaired;

  /// The pairing that just happened finished a recovery.
  bool get justRecovered => _connection.justRecovered;

  /// The app runs on a simulated device; nothing is real.
  bool get demo => _connection.demoDevice != null;

  /// The simulated device of the demo mode, so the UI can make it do things.
  MockDevice? get demoDevice => _connection.demoDevice;

  Future<void> load() => _connection.load();

  /// Connects to the paired device, or pairs with [id] when given. [password] is one the user
  /// typed in, tried before the empty password of an un-paired device.
  Future<void> connect({String? id, String? name, String? password}) =>
      _connection.connect(id: id, name: name, password: password);

  /// Erases the password of the locked device, so that it can be paired after its next reboot.
  Future<void> resetLockedDevice() => _connection.resetLockedDevice();

  /// Leaves the locked or restart screen without pairing.
  Future<void> cancelPairing() => _connection.cancelPairing();
  Future<void> disconnect() => _connection.disconnect();

  /// Forgets the device. With [unpair], also clears its password so another app can pair it.
  Future<void> forget({bool unpair = false}) => _connection.forget(unpair: unpair);

  /// Starts the demo mode: a simulated device, nothing stored.
  Future<void> startDemo() => _connection.startDemo();
  Future<void> exitDemo() => _connection.exitDemo();
  void acknowledgePaired() => _connection.acknowledgePaired();
  void clearError() => _connection.clearError();

  // The connected device, from [HaloDevice]. Commands do nothing while no device is ready; a
  // failure lands in [error], and a refusal in [refused] too.

  DeviceState? get state => _device.state;
  String? get firmware => _device.firmware;
  String? get bootloader => _device.bootloader;
  String? get serial => _device.serial;

  /// Times the alarm went off since the app last asked; 0 once [dismissAlarmRecap] ran.
  int get alarmTriggers => _device.alarmTriggers;
  bool get lightOn => _device.lightOn;
  LightMode get lightMode => _device.lightMode;
  int get lightBrightness => _device.lightBrightness;
  bool get lowBattery => _device.lowBattery;

  /// While true, taps on the device do not run shortcuts: a screen is listening to them.
  bool get captureTaps => _device.captureTaps;
  set captureTaps(bool value) => _device.captureTaps = value;

  /// Taps on the device.
  Stream<TapEvent> get taps => _device.taps;

  /// Unsolicited messages from the connected device.
  Stream<Uint8List> get deviceEvents => _device.deviceEvents;

  void dismissAlarmRecap() {
    _device.dismissAlarmRecap();
    notifyListeners();
  }

  Future<void> refresh() => _device.refresh();
  Future<void> setLight(bool on) => _device.setLight(on);

  /// With [auto], the device keeps the light on only while the bike moves.
  Future<void> setLightAuto(bool auto) => _device.setLightAuto(auto);
  Future<void> setLightSettings({LightMode? mode, int? brightness}) =>
      _device.setLightSettings(mode: mode, brightness: brightness);
  Future<void> horn() => _device.horn();
  Future<void> chime() => _device.chime();
  Future<void> showMessage(String text, NotificationIcon icon) => _device.showMessage(text, icon);
  Future<void> showClock() => _device.showClock();
  Future<void> showLogo() => _device.showLogo();
  Future<void> showBattery() => _device.showBattery();

  /// Shows a ring filled to [percent] for a few seconds.
  Future<void> showProgress(int percent) => _device.showProgress(percent);
  Future<void> touchTutorial() => _device.touchTutorial();
  Future<void> setTouchSounds(bool on) => _device.setTouchSounds(on);

  /// Sets the device's clock from the phone's.
  Future<bool> syncClock() => _device.syncClock();

  /// Plays one state of the device's own alarm demonstration.
  Future<void> alarmDemo(AlarmDemo state) => _device.alarmDemo(state);

  /// Arms or disarms the alarm. Armed, the device arms itself whenever this phone is not
  /// connected and it is not charging; the tap code disarms it by hand.
  Future<void> setAlarm({required bool armed, String? tapCode, bool? vigilant}) =>
      _device.setAlarm(armed: armed, tapCode: tapCode, vigilant: vigilant);
  Future<void> rename(String name) => _device.rename(name);
  Future<void> perform(HaloAction action) => _device.perform(action);

  /// Sends display commands in order, for navigation. A command the device refuses is skipped.
  Future<void> sendCommands(Iterable<Uint8List> commands) => _device.sendCommands(commands);

  /// Runs a command for the device and remembers it, so that "Try again" on a refusal can repeat
  /// it with [retryLast].
  Future<void> attempt(Future<void> Function() action) {
    _lastAttempt = action;
    return action();
  }

  /// Repeats the command that [attempt] ran last; does nothing if there is none.
  Future<void> retryLast() async => _lastAttempt?.call();

  /// Turns the device off. It wakes when it is plugged in or tapped.
  Future<void> shutdown() async {
    if (await _device.shutdown()) await disconnect();
  }

  // Tap shortcuts and the live log.

  /// Tap patterns that can carry a shortcut.
  static const tapPatterns = TapShortcuts.patterns;

  HaloAction shortcut(String pattern) => _shortcuts.actionFor(pattern);

  Future<void> setShortcut(String pattern, HaloAction action) async {
    await _shortcuts.set(pattern, action);
    notifyListeners();
  }

  /// The live log, oldest first, at most [HaloLog.limit] lines. [logTick] changes with every
  /// new line.
  List<LogEntry> get log => _log.entries;
  ValueNotifier<int> get logTick => _log.tick;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _connection.dispose();
    _device.dispose();
    _log.dispose();
    super.dispose();
  }
}
