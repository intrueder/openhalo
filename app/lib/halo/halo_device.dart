import 'dart:async';
import 'dart:typed_data';

import 'package:sh2_core/sh2_core.dart';

import '../core/battery.dart';
import '../core/settings.dart';
import 'data/halo_store.dart';
import 'halo_command.dart';
import 'halo_log.dart';
import 'tap_shortcuts.dart';

/// The connected device: its commands, readings and events.
///
/// The controller attaches the session once the device has accepted the password, and detaches
/// it when the link closes. Readings stay after that, so the screens can show the last battery
/// level. Settings that the device forgets, such as the light's, are stored with the paired
/// device through [keepHalo].
class HaloDevice {
  HaloDevice({
    required this.log,
    required this.settings,
    required this.shortcuts,
    required this.savedHalo,
    required this.keepHalo,
    required this.onChanged,
    required this.onResult,
    required this.onLinkLost,
    DateTime Function()? clock,
    this.statePoll = const Duration(seconds: 30),
  }) : _clock = clock ?? DateTime.now;

  final HaloLog log;
  final AppSettings settings;
  final TapShortcuts shortcuts;

  /// The paired device as stored, and how to store a changed one.
  final SavedHalo? Function() savedHalo;
  final Future<void> Function(SavedHalo halo) keepHalo;

  /// Called when a reading or a stored setting changed.
  final void Function() onChanged;

  /// Called after every command: with null when it succeeded, otherwise with what it threw.
  final void Function(HaloCommand what, Object? failure) onResult;

  /// Called when the attached session's events end: the link is gone.
  final void Function() onLinkLost;

  /// How often battery, light and temperature are read while connected.
  final Duration statePoll;
  final DateTime Function() _clock;

  /// The language of the device's own words. The app is in English only.
  static const _language = 'en';

  /// How long the ring of [showProgress] stays.
  static const _progressShown = Duration(seconds: 4);

  Sh2Session? _session;
  StreamSubscription<Uint8List>? _events;
  Timer? _poll;
  Timer? _progressOff;

  DeviceState? get state => _state;
  DeviceState? _state;

  String? get firmware => _firmware;
  String? _firmware;

  String? get bootloader => _bootloader;
  String? _bootloader;

  String? get serial => _serial;
  String? _serial;

  /// Times the alarm went off since the app last asked; 0 once [dismissAlarmRecap] ran.
  int get alarmTriggers => _alarmTriggers;
  int _alarmTriggers = 0;

  bool get lightOn => _state?.lightOn ?? false;
  LightMode get lightMode =>
      (savedHalo()?.lightBlinking ?? false) ? LightMode.blinking : LightMode.steady;
  int get lightBrightness => savedHalo()?.lightBrightness ?? 100;
  bool get lowBattery {
    final state = _state;
    return state != null && state.batteryPercent <= lowBatteryPercent && !state.pluggedIn;
  }

  /// While true, taps on the device do not run shortcuts: a screen is listening to them.
  bool captureTaps = false;

  /// Taps on the device.
  Stream<TapEvent> get taps => _taps.stream;
  final _taps = StreamController<TapEvent>.broadcast();

  /// Unsolicited messages from the connected device.
  Stream<Uint8List> get deviceEvents => _deviceEvents.stream;
  final _deviceEvents = StreamController<Uint8List>.broadcast();

  void attach(Sh2Session session) {
    _session = session;
    _events = session.events.listen(
      _onEvent,
      onDone: () {
        if (identical(_session, session)) onLinkLost();
      },
    );
  }

  Future<void> detach() async {
    _poll?.cancel();
    _poll = null;
    _progressOff?.cancel();
    _progressOff = null;
    _session = null;
    final events = _events;
    _events = null;
    await events?.cancel();
  }

  /// What the official app did on every connection: read the versions, set the clock, re-send
  /// the alarm and light setup, then read the state every [statePoll].
  Future<void> setUp(SavedHalo halo) async {
    final session = _session;
    if (session == null) return;
    await _run(HaloCommand.setup, (s) async {
      final versions = await s.getVersions();
      _firmware = versions.firmware;
      _bootloader = versions.bootloader;
      await s.transceive(Sh2Commands.localization(_clock(), _language), step: 'localization');
      // Read before the configuration is sent again: reading resets the device's counter.
      final report = AlarmReport.parse(
        await s.transceive(Sh2Commands.alarmReport(), step: 'alarmReport'),
      );
      if (report != null && halo.tapCode.isNotEmpty) _alarmTriggers += report.triggerCount;
      if (halo.tapCode.isNotEmpty) {
        await s.configureAlarm(
          armed: halo.alarmArmed,
          tapCode: TapCode.parse(halo.tapCode),
          vigilant: halo.alarmVigilant,
        );
      }
      // The device keeps the light settings in memory only.
      if (halo.blinkUnlocked || halo.lightBrightness != 100) {
        await s.transceive(
          Sh2Commands.frontLightSettings(
            mode: halo.lightBlinking ? LightMode.blinking : LightMode.steady,
            brightness: halo.lightBrightness,
            silent: true,
          ),
          step: 'frontLightSettings',
        );
      }
      if (!halo.touchSounds) {
        await s.transceive(Sh2Commands.touchSounds(on: false), step: 'touchSounds');
      }
      try {
        _serial = await s.getSerial();
      } on Sh2Exception {
        _serial = null; // Shown as unknown; nothing depends on it.
      }
      _state = await s.getState();
      onChanged();
    });
    if (!identical(_session, session)) return;
    _poll?.cancel();
    _poll = Timer.periodic(statePoll, (_) {
      if (identical(_session, session)) unawaited(refresh());
    });
  }

  /// Forgets the readings of the device, for another device or none.
  void clearReadings() {
    _state = null;
    _alarmTriggers = 0;
  }

  void dismissAlarmRecap() => _alarmTriggers = 0;

  Future<void> refresh() async {
    await _run(HaloCommand.state, (s) async {
      _state = await s.getState();
      onChanged();
    });
  }

  Future<void> setLight(bool on) async {
    final auto = savedHalo()?.lightAuto ?? false;
    if (await _run(
      HaloCommand.light,
      (s) => s.send(
        Sh2Commands.frontLight(on: on, onlyWhileMoving: auto),
        step: 'frontLight',
      ),
    )) {
      await refresh();
    }
  }

  /// With [auto], the device keeps the light on only while the bike moves.
  Future<void> setLightAuto(bool auto) async {
    final halo = savedHalo();
    if (halo == null) return;
    await _keep(halo.copyWith(lightAuto: auto));
    if (lightOn) await setLight(true);
  }

  Future<void> setLightSettings({LightMode? mode, int? brightness}) async {
    final halo = savedHalo();
    if (halo == null) return;
    final blinking = (mode ?? lightMode) == LightMode.blinking;
    final percent = (brightness ?? lightBrightness).clamp(10, 100);
    // A new device refuses to blink until the short form of the command lifted its lock.
    final unlock = blinking && !halo.blinkUnlocked;
    final command = unlock
        ? Sh2Commands.frontLightUnlockBlinking(mode: LightMode.blinking, brightness: percent)
        : Sh2Commands.frontLightSettings(
            mode: blinking ? LightMode.blinking : LightMode.steady,
            brightness: percent,
          );
    if (await _run(HaloCommand.lightSettings, (s) => s.send(command, step: 'frontLightSettings'))) {
      await _keep(
        halo.copyWith(
          lightBrightness: percent,
          lightBlinking: blinking,
          blinkUnlocked: halo.blinkUnlocked || unlock,
        ),
      );
    }
  }

  Future<void> horn() => _run(
    HaloCommand.horn,
    (s) => s.send(Sh2Commands.playSound(Sh2Commands.hornTrack, volume: 100)),
  );

  Future<void> chime() =>
      _run(HaloCommand.sound, (s) => s.send(Sh2Commands.playSound(Sh2Commands.infoTrack)));

  Future<void> showMessage(String text, NotificationIcon icon) =>
      _run(HaloCommand.message, (s) => s.send(Sh2Commands.notification(icon: icon, text: text)));

  Future<void> showClock() => _run(
    HaloCommand.clock,
    (s) => s.send(Sh2Commands.showClock(_clock(), is24h: settings.is24h), step: 'clock'),
  );

  Future<void> showLogo() =>
      _run(HaloCommand.logo, (s) => s.send(Sh2Commands.logo(), step: 'logo'));

  Future<void> showBattery() =>
      _run(HaloCommand.battery, (s) => s.send(Sh2Commands.showBattery(), step: 'battery'));

  /// Shows a ring filled to [percent] for a few seconds.
  Future<void> showProgress(int percent) => _run(HaloCommand.progress, (s) async {
    await s.send(Sh2Commands.progress(percent), step: 'progress');
    _progressOff?.cancel();
    _progressOff = Timer(_progressShown, () {
      _progressOff = null;
      if (identical(_session, s)) s.transceive(Sh2Commands.progressOff()).ignore();
    });
  });

  Future<void> touchTutorial() =>
      _run(HaloCommand.tutorial, (s) => s.send(Sh2Commands.touchTutorial(), step: 'tutorial'));

  Future<void> setTouchSounds(bool on) async {
    final halo = savedHalo();
    if (halo == null) return;
    if (await _run(
      HaloCommand.touchSounds,
      (s) => s.send(Sh2Commands.touchSounds(on: on), step: 'touchSounds'),
    )) {
      await _keep(halo.copyWith(touchSounds: on));
    }
  }

  /// Sets the device's clock from the phone's.
  Future<bool> syncClock() => _run(
    HaloCommand.clock,
    (s) => s.send(Sh2Commands.localization(_clock(), _language), step: 'localization'),
  );

  /// Turns the device off; returns whether it accepted. It wakes when plugged in or tapped.
  Future<bool> shutdown() =>
      _run(HaloCommand.shutdown, (s) => s.transceive(Sh2Commands.shutdown(), step: 'shutdown'));

  /// Clears the device's password, so that another app can pair it.
  Future<bool> unpair() => _run(
    HaloCommand.unpair,
    (s) => s.send(Sh2Commands.setPassword(const []), step: 'setPassword'),
  );

  /// Plays one state of the device's own alarm demonstration.
  Future<void> alarmDemo(AlarmDemo state) => _run(
    HaloCommand.alarmDemo,
    (s) => s.send(Sh2Commands.alarmDemo(state, progress: 30), step: 'alarmDemo'),
  );

  /// Arms or disarms the alarm. Armed, the device arms itself whenever this phone is not
  /// connected and it is not charging; the tap code disarms it by hand.
  Future<void> setAlarm({required bool armed, String? tapCode, bool? vigilant}) async {
    final halo = savedHalo();
    if (halo == null) return;
    final code = tapCode ?? halo.tapCode;
    final sensitive = vigilant ?? halo.alarmVigilant;
    if (await _run(
      HaloCommand.alarm,
      (s) => s.configureAlarm(armed: armed, tapCode: TapCode.parse(code), vigilant: sensitive),
    )) {
      await _keep(halo.copyWith(alarmArmed: armed, tapCode: code, alarmVigilant: sensitive));
    }
  }

  Future<void> rename(String name) async {
    final halo = savedHalo();
    if (halo == null || name.trim().isEmpty) return;
    if (await _run(
      HaloCommand.rename,
      (s) => s.send(Sh2Commands.setName(name.trim()), step: 'setName'),
    )) {
      await _keep(halo.copyWith(name: name.trim()));
    }
  }

  Future<void> perform(HaloAction action) => switch (action) {
    HaloAction.none => Future.value(),
    HaloAction.horn => horn(),
    HaloAction.clock => showClock(),
    HaloAction.battery => showBattery(),
    HaloAction.light => setLight(!lightOn),
  };

  /// Sends display commands in order, for navigation. Does nothing while not connected; a
  /// command the device refuses is skipped.
  Future<void> sendCommands(Iterable<Uint8List> commands) async {
    final session = _session;
    if (session == null) return;
    try {
      for (final command in commands) {
        await session.transceive(command, step: 'navigation');
      }
    } on Object catch (e) {
      // Callers send and move on (rides, alerts): the next position update sends the current
      // instruction again. A failed Bluetooth write is not an Sh2Exception, so catch everything.
      if (e is! Sh2Exception) log.note(LogKind.app, 'display commands failed: $e');
    }
  }

  void _onEvent(Uint8List raw) {
    _deviceEvents.add(raw);
    final current = _state;
    switch (DeviceEvent.parse(raw)) {
      case BatteryEvent e when current != null:
        _state = current.copyWith(
          batteryPercent: e.percent,
          temperatureCelsius: e.temperatureCelsius,
          pluggedIn: e.pluggedIn,
        );
        onChanged();
      case LightEvent e when current != null:
        _state = current.copyWith(lightOn: e.on);
        onChanged();
      case TapEvent e:
        _taps.add(e);
        if (!captureTaps) unawaited(perform(shortcuts.actionFor(e.pattern)));
      default:
    }
  }

  Future<void> _keep(SavedHalo halo) async {
    await keepHalo(halo);
    onChanged();
  }

  /// Runs [action] on the attached session and reports the result; returns whether it
  /// succeeded.
  ///
  /// When the session was detached meanwhile, the connection ended under the command: by a
  /// disconnect the user asked for, or by a lost link, which the connection reports itself. The
  /// command's own result, typically "connection lost", is then not reported.
  Future<bool> _run(HaloCommand what, Future<void> Function(Sh2Session) action) async {
    final session = _session;
    if (session == null) return false;
    try {
      await action(session);
    } on Object catch (e) {
      if (identical(_session, session)) onResult(what, e);
      return false;
    }
    if (identical(_session, session)) onResult(what, null);
    return true;
  }

  void dispose() {
    _poll?.cancel();
    _progressOff?.cancel();
    unawaited(_deviceEvents.close());
    unawaited(_taps.close());
  }
}
