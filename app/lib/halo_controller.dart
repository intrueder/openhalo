import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sh2_core/sh2_core.dart';
import 'package:sh2_core/testing.dart';

import 'battery.dart';
import 'halo_link.dart';
import 'halo_store.dart';
import 'settings.dart';

enum HaloPhase {
  /// No device is paired with this app.
  unpaired,

  /// A device is paired but not connected.
  disconnected,
  connecting,

  /// The device holds a password this app does not know (set by the official app).
  locked,

  /// The password reset was sent; it takes effect when the device reboots.
  awaitingReboot,
  ready,
}

/// What a tap pattern on the device does.
enum HaloAction { none, horn, clock, battery, light }

/// A command of the controller to the device, as named in the live log and on a refusal.
enum HaloCommand {
  /// Turns the front light on or off.
  light('light'),

  /// Changes how the front light shines.
  lightSettings('light settings'),

  /// Arms, disarms or sets up the alarm.
  alarm('alarm'),

  /// Plays a state of the alarm.
  alarmDemo('alarm demo'),

  /// Sounds the horn.
  horn('horn'),

  /// Plays a sound.
  sound('sound'),

  /// Shows a short text.
  message('message'),

  /// Shows or sets the clock.
  clock('clock'),

  /// Shows the logo.
  logo('logo'),

  /// Shows the battery level on the ring.
  battery('battery'),

  /// Fills the ring to a percentage.
  progress('progress'),

  /// Plays the touch tutorial.
  tutorial('tutorial'),

  /// Turns the touch sounds on or off.
  touchSounds('touch sounds'),

  /// Renames the device.
  rename('rename'),

  /// Sets the device up after connecting.
  setup('setup'),

  /// Reads battery, light and temperature.
  state('state'),

  /// Turns the device off.
  shutdown('shutdown'),

  /// Clears the device password.
  unpair('unpair');

  const HaloCommand(this.label);

  /// How the live log names it.
  final String label;
}

/// Who speaks in a line of the live log.
enum LogKind {
  /// A command the app sent to the device.
  command('tx'),

  /// The device's reply to a command.
  reply('rx'),

  /// A message the device sent unasked.
  event('ev'),

  /// A note of the app itself: a change of phase, a failure.
  app('app');

  const LogKind(this.tag);

  /// The short name of the kind in a copied log.
  final String tag;
}

/// One line of the live log.
class LogEntry {
  LogEntry(this.time, this.kind, this.text);
  final DateTime time;
  final LogKind kind;
  final String text;
}

/// Pairing, connection and commands for one SmartHalo 2.
class HaloController extends ChangeNotifier {
  HaloController({
    required this.store,
    required this.connector,
    AppSettings? settings,
    this.autoReconnect = false,
    this.retryDelays = const [
      Duration(milliseconds: 500),
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 30),
    ],
    this.rebootPoll = const Duration(seconds: 30),
    this.launchQuietAttempts = 3,
  }) : settings = settings ?? AppSettings(MemoryStore());

  final HaloStore store;
  final HaloConnector connector;
  final AppSettings settings;

  /// Whether the app connects again by itself: at launch, after the link drops, and while it
  /// waits for a device to restart during recovery.
  final bool autoReconnect;

  /// Waits before the automatic attempts; the last one repeats.
  final List<Duration> retryDelays;

  /// How often the app looks for the device while it waits for its restart.
  final Duration rebootPoll;

  /// Automatic attempts at launch that may fail while the screen still says "connecting".
  final int launchQuietAttempts;
  int _quietAttempts = 0;

  /// Tap patterns that can carry a shortcut. Two short taps belong to the firmware.
  static const tapPatterns = ['s', 'l', 'sl', 'ls', 'll', 'sss', 'lll'];
  static const _defaultShortcuts = {
    'l': HaloAction.light,
    'sl': HaloAction.horn,
    'ls': HaloAction.clock,
    'll': HaloAction.battery,
  };

  HaloPhase get phase => _phase;
  HaloPhase _phase = HaloPhase.unpaired;

  SavedHalo? get saved => _saved;
  SavedHalo? _saved;

  /// Last failure, in words for the user.
  String? get error => _error;
  String? _error;

  /// Set when the device answered a command with a refusal: that command.
  HaloCommand? get refused => _refused;
  HaloCommand? _refused;

  DeviceState? get state => _state;
  DeviceState? _state;

  String? get firmware => _firmware;
  String? _firmware;

  String? get bootloader => _bootloader;
  String? _bootloader;

  String? get serial => _serial;
  String? _serial;

  /// How far the current connection attempt is: 1/3 once the link is up, 2/3 after the key
  /// exchange, 1 once the device accepted the password.
  double get connectProgress => _connectProgress;
  double _connectProgress = 0;

  /// An automatic attempt is running or scheduled.
  bool get retrying => _retryTimer != null || (_busy && _automatic);

  /// The device was paired, or came back from recovery, a moment ago. The UI celebrates, then
  /// calls [acknowledgePaired].
  bool get justPaired => _justPaired;
  bool _justPaired = false;

  /// The pairing that just happened finished a recovery.
  bool get justRecovered => _justRecovered;
  bool _justRecovered = false;

  /// Times the alarm went off since the app last asked; 0 once [dismissAlarmRecap] ran.
  int get alarmTriggers => _alarmTriggers;
  int _alarmTriggers = 0;

  bool get lightOn => _state?.lightOn ?? false;
  LightMode get lightMode =>
      (_saved?.lightBlinking ?? false) ? LightMode.blinking : LightMode.steady;
  int get lightBrightness => _saved?.lightBrightness ?? 100;
  bool get lowBattery =>
      _state != null && _state!.batteryPercent <= lowBatteryPercent && !_state!.pluggedIn;

  /// The app runs on a simulated device; nothing is real.
  bool get demo => _demoDevice != null;

  /// The simulated device of the demo mode, so the UI can make it do things.
  MockDevice? get demoDevice => _demoDevice;
  MockDevice? _demoDevice;
  final _demoStore = TransientHaloStore();

  /// While true, taps on the device do not run shortcuts: a screen is listening to them.
  bool captureTaps = false;

  /// Taps on the device.
  Stream<TapEvent> get taps => _taps.stream;
  final _taps = StreamController<TapEvent>.broadcast();

  /// Unsolicited messages from the connected device.
  Stream<Uint8List> get deviceEvents => _deviceEvents.stream;
  final _deviceEvents = StreamController<Uint8List>.broadcast();

  /// The live log, oldest first, at most 400 lines. [logTick] changes with every new line.
  final log = <LogEntry>[];
  final logTick = ValueNotifier<int>(0);

  HaloStore get _store => demo ? _demoStore : store;

  HaloLink? _link;
  Sh2Session? _session;
  StreamSubscription<Uint8List>? _events;
  Timer? _poll;
  Timer? _retryTimer;

  /// Clears the ring that [showProgress] filled.
  Timer? _progressOff;
  int _attempt = 0;
  bool _busy = false;

  /// Counts connection attempts given up by the user, so that a late result of one is ignored.
  int _abandoned = 0;
  bool _automatic = false;
  bool _wanted = false;
  bool _disposed = false;

  /// Device the user picked while it is still locked or being paired.
  ({String id, String name})? _candidate;

  Future<void> load() async {
    try {
      _saved = await store.load();
    } on Object {
      // Secure storage can fail to decrypt, for example after a restore onto another phone.
      // Start unpaired rather than stuck; the password can still be typed in when pairing.
      _saved = null;
    }
    final reconnecting = autoReconnect && _saved != null && !_saved!.awaitingReboot;
    _phase = switch (_saved) {
      null => HaloPhase.unpaired,
      SavedHalo(awaitingReboot: true) => HaloPhase.awaitingReboot,
      // At launch the first attempts often fail while Bluetooth wakes up: show them as
      // connecting, and "out of range" only once those have failed.
      _ => reconnecting ? HaloPhase.connecting : HaloPhase.disconnected,
    };
    _quietAttempts = reconnecting ? launchQuietAttempts : 0;
    _wanted = _saved != null;
    notifyListeners();
    if (autoReconnect && _wanted) unawaited(_attemptAutomatically());
  }

  /// Connects to the paired device, or pairs with [id] when given. [password] is one the user
  /// typed in, tried before the empty password of an un-paired device.
  Future<void> connect({String? id, String? name, String? password}) async {
    if (_busy) return;
    if (id != null) _candidate = (id: id, name: name ?? 'SmartHalo');
    _wanted = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    await _connect(automatic: false, typed: password);
  }

  Future<void> _attemptAutomatically() async {
    _retryTimer = null;
    if (_busy || !_wanted || _disposed) return;
    await _connect(automatic: true);
  }

  Future<void> _connect({required bool automatic, String? typed}) async {
    final target = _candidate?.id ?? _saved?.id;
    if (target == null) return;
    final previous = _phase;
    final attempt = _abandoned;
    void stillWanted() {
      if (attempt != _abandoned) throw const _Abandoned();
    }

    _busy = true;
    _automatic = automatic;
    _connectProgress = 0;
    // An automatic attempt keeps the screen the user is on: "out of range" or "restart it".
    if (!automatic) {
      _setPhase(HaloPhase.connecting, clearError: true);
    } else {
      notifyListeners();
    }
    try {
      await _open(target, attempt: attempt);
      _progress(1 / 3);
      final session = _session!;
      await session.establishLink();
      stillWanted();
      _progress(2 / 3);
      final saved = _saved?.id == target ? _saved : null;
      if (saved != null && await session.authenticate(saved.password.codeUnits)) {
        await _saveAndFinish(
          saved.copyWith(awaitingReboot: false),
          recovered: saved.awaitingReboot,
        );
      } else if (typed != null && typed.isNotEmpty && await session.authenticate(typed.codeUnits)) {
        await _saveAndFinish(
          SavedHalo(
            id: target,
            name: saved?.name ?? _candidate?.name ?? 'SmartHalo',
            password: typed,
          ),
          paired: true,
        );
      } else if (await session.authenticate(const [])) {
        // Un-paired device: give it a password. It is stored first, as it is the only copy.
        final halo = SavedHalo(
          id: target,
          name: saved?.name ?? _candidate?.name ?? 'SmartHalo',
          password: saved?.password ?? Sh2Crypto.generatePassword(),
          alarmArmed: saved?.alarmArmed ?? false,
          tapCode: saved?.tapCode ?? '',
        );
        await _store.save(halo);
        _saved = halo;
        await session.setPassword(halo.password.codeUnits);
        await _saveAndFinish(halo, paired: true, recovered: saved?.awaitingReboot ?? false);
      } else {
        await _drop();
        if (typed != null && typed.isNotEmpty) _error = 'The device did not accept that password.';
        _setPhase(saved?.awaitingReboot ?? false ? HaloPhase.awaitingReboot : HaloPhase.locked);
      }
    } on Object catch (e) {
      if (attempt != _abandoned) {
        // Given up while it hung. Whoever gave up has closed the link and set the phase.
        return;
      }
      await _drop();
      _note(LogKind.app, 'connect failed: ${e is HaloLinkException ? e.detail : e}');
      // A device out of range is the expected result of an automatic attempt: the screen says
      // so, without a banner. Only an attempt the user asked for explains what went wrong.
      if (!automatic) _error = _describe(e);
      final quiet = automatic && previous == HaloPhase.connecting && _quietAttempts > 0;
      if (quiet) _quietAttempts--;
      _setPhase(
        quiet
            ? HaloPhase.connecting
            : previous == HaloPhase.ready || previous == HaloPhase.connecting
            ? HaloPhase.disconnected
            : previous,
      );
    } finally {
      if (attempt == _abandoned) {
        _busy = false;
        _automatic = false;
      }
    }
    _scheduleRetry();
  }

  /// Gives up the attempt in flight, which may hang for as long as Android keeps trying.
  void _abandon() {
    _abandoned++;
    _busy = false;
    _automatic = false;
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (!autoReconnect || !_wanted || _disposed) return;
    final delay = switch (_phase) {
      HaloPhase.awaitingReboot => rebootPoll,
      HaloPhase.disconnected || HaloPhase.connecting =>
        retryDelays[_attempt < retryDelays.length ? _attempt : retryDelays.length - 1],
      _ => null,
    };
    if (delay == null) return;
    _attempt++;
    _retryTimer = Timer(delay, _attemptAutomatically);
    notifyListeners();
  }

  /// Erases the password of the locked device, so that it can be paired after its next reboot.
  Future<void> resetLockedDevice() async {
    final target = _candidate ?? (_saved == null ? null : (id: _saved!.id, name: _saved!.name));
    if (target == null || _busy) return;
    final previous = _phase;
    // Leaving the screen with cancelPairing gives the reset up: nothing of it may land after.
    final attempt = _abandoned;
    _busy = true;
    _setPhase(HaloPhase.connecting, clearError: true);
    try {
      await _open(target.id, attempt: attempt);
      await _session!.resetPassword();
      if (attempt != _abandoned) return;
      final halo = SavedHalo(
        id: target.id,
        name: target.name,
        password: _saved?.id == target.id ? _saved!.password : Sh2Crypto.generatePassword(),
        awaitingReboot: true,
      );
      await _store.save(halo);
      _saved = halo;
      _wanted = true;
      await _drop();
      _setPhase(HaloPhase.awaitingReboot);
    } on Object catch (e) {
      // Given up while it ran: whoever gave up has closed the link and set the phase.
      if (attempt != _abandoned) return;
      await _drop();
      _error = e is Sh2CommandException && e.step == 'resetPassword'
          ? 'The device refused the reset. Its firmware may differ from the published one.'
          : _describe(e);
      _setPhase(previous);
    } finally {
      if (attempt == _abandoned) _busy = false;
    }
    if (attempt != _abandoned) return;
    _scheduleRetry();
  }

  /// Leaves the locked or restart screen without pairing.
  Future<void> cancelPairing() async {
    _abandon();
    _wanted = false;
    _retryTimer?.cancel();
    _retryTimer = null;
    await _drop();
    _candidate = null;
    if (_saved?.awaitingReboot ?? false) {
      await _store.clear();
      _saved = null;
    }
    _setPhase(_saved == null ? HaloPhase.unpaired : HaloPhase.disconnected, clearError: true);
  }

  Future<void> disconnect() async {
    _abandon();
    _wanted = false;
    _retryTimer?.cancel();
    _retryTimer = null;
    await _drop();
    if (_phase == HaloPhase.ready || _phase == HaloPhase.connecting) {
      _setPhase(HaloPhase.disconnected);
    }
  }

  /// Forgets the device. With [unpair], also clears its password so another app can pair it.
  Future<void> forget({bool unpair = false}) async {
    if (unpair && _phase == HaloPhase.ready) {
      await _run(
        HaloCommand.unpair,
        (s) => s.send(Sh2Commands.setPassword(const []), step: 'setPassword'),
      );
    }
    _abandon();
    _wanted = false;
    _retryTimer?.cancel();
    _retryTimer = null;
    await _drop();
    await _store.clear();
    _saved = null;
    _candidate = null;
    _state = null;
    _alarmTriggers = 0;
    _setPhase(HaloPhase.unpaired, clearError: true);
  }

  /// Starts the demo mode: a simulated device, nothing stored.
  Future<void> startDemo() async {
    if (demo) return;
    await _drop();
    _retryTimer?.cancel();
    _retryTimer = null;
    _demoDevice = MockDevice()
      ..battery = 82
      ..temperature = 14
      ..pluggedIn = false
      ..lightOn = false;
    _demoStore.halo = null;
    _saved = null;
    _phase = HaloPhase.unpaired;
    await connect(id: 'demo', name: 'Demo Halo');
    _justPaired = false;
    notifyListeners();
  }

  Future<void> exitDemo() async {
    if (!demo) return;
    await _drop();
    _demoDevice = null;
    _state = null;
    _error = null;
    _candidate = null;
    await load();
  }

  void acknowledgePaired() {
    _justPaired = false;
    _justRecovered = false;
    notifyListeners();
  }

  void dismissAlarmRecap() {
    _alarmTriggers = 0;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    _refused = null;
    notifyListeners();
  }

  Future<void> setLight(bool on) async {
    final auto = _saved?.lightAuto ?? false;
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
    final halo = _saved;
    if (halo == null) return;
    _saved = halo.copyWith(lightAuto: auto);
    await _store.save(_saved!);
    notifyListeners();
    if (lightOn) await setLight(true);
  }

  Future<void> setLightSettings({LightMode? mode, int? brightness}) async {
    final halo = _saved;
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
      _saved = halo.copyWith(
        lightBrightness: percent,
        lightBlinking: blinking,
        blinkUnlocked: halo.blinkUnlocked || unlock,
      );
      await _store.save(_saved!);
      notifyListeners();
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
    (s) => s.send(Sh2Commands.showClock(DateTime.now(), is24h: settings.is24h), step: 'clock'),
  );

  Future<void> showLogo() =>
      _run(HaloCommand.logo, (s) => s.send(Sh2Commands.logo(), step: 'logo'));

  Future<void> showBattery() =>
      _run(HaloCommand.battery, (s) => s.send(Sh2Commands.showBattery(), step: 'battery'));

  /// Shows a ring filled to [percent] for a few seconds.
  Future<void> showProgress(int percent) => _run(HaloCommand.progress, (s) async {
    await s.send(Sh2Commands.progress(percent), step: 'progress');
    _progressOff?.cancel();
    _progressOff = Timer(const Duration(seconds: 4), () {
      _progressOff = null;
      if (identical(_session, s)) s.transceive(Sh2Commands.progressOff()).ignore();
    });
  });

  Future<void> touchTutorial() =>
      _run(HaloCommand.tutorial, (s) => s.send(Sh2Commands.touchTutorial(), step: 'tutorial'));

  Future<void> setTouchSounds(bool on) async {
    final halo = _saved;
    if (halo == null) return;
    if (await _run(
      HaloCommand.touchSounds,
      (s) => s.send(Sh2Commands.touchSounds(on: on), step: 'touchSounds'),
    )) {
      _saved = halo.copyWith(touchSounds: on);
      await _store.save(_saved!);
      notifyListeners();
    }
  }

  /// Sets the device's clock from the phone's.
  Future<bool> syncClock() => _run(
    HaloCommand.clock,
    (s) => s.send(Sh2Commands.localization(DateTime.now(), 'en'), step: 'localization'),
  );

  /// Turns the device off. It wakes when it is plugged in or tapped.
  Future<void> shutdown() async {
    if (await _run(
      HaloCommand.shutdown,
      (s) => s.transceive(Sh2Commands.shutdown(), step: 'shutdown'),
    )) {
      await disconnect();
    }
  }

  /// Plays one state of the device's own alarm demonstration.
  Future<void> alarmDemo(AlarmDemo state) => _run(
    HaloCommand.alarmDemo,
    (s) => s.send(Sh2Commands.alarmDemo(state, progress: 30), step: 'alarmDemo'),
  );

  /// Arms or disarms the alarm. Armed, the device arms itself whenever this phone is not
  /// connected and it is not charging; the tap code disarms it by hand.
  Future<void> setAlarm({required bool armed, String? tapCode, bool? vigilant}) async {
    final halo = _saved;
    if (halo == null) return;
    final code = tapCode ?? halo.tapCode;
    final sensitive = vigilant ?? halo.alarmVigilant;
    final ok = await _run(
      HaloCommand.alarm,
      (s) => s.configureAlarm(armed: armed, tapCode: TapCode.parse(code), vigilant: sensitive),
    );
    if (ok) {
      _saved = halo.copyWith(alarmArmed: armed, tapCode: code, alarmVigilant: sensitive);
      await _store.save(_saved!);
      notifyListeners();
    }
  }

  Future<void> rename(String name) async {
    final halo = _saved;
    if (halo == null || name.trim().isEmpty) return;
    if (await _run(
      HaloCommand.rename,
      (s) => s.send(Sh2Commands.setName(name.trim()), step: 'setName'),
    )) {
      _saved = halo.copyWith(name: name.trim());
      await _store.save(_saved!);
      notifyListeners();
    }
  }

  HaloAction shortcut(String pattern) {
    final stored = settings.getString('tap.$pattern');
    return HaloAction.values.where((a) => a.name == stored).firstOrNull ??
        _defaultShortcuts[pattern] ??
        HaloAction.none;
  }

  Future<void> setShortcut(String pattern, HaloAction action) async {
    await settings.setString('tap.$pattern', action.name);
    notifyListeners();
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
    if (session == null || _phase != HaloPhase.ready) return;
    try {
      for (final command in commands) {
        await session.transceive(command, step: 'navigation');
      }
    } on Object catch (e) {
      // Callers send and move on (rides, alerts): the next position update sends the current
      // instruction again. A failed Bluetooth write is not an Sh2Exception, so catch everything.
      if (e is! Sh2Exception) _note(LogKind.app, 'display commands failed: $e');
    }
  }

  Future<void> refresh() async {
    await _run(HaloCommand.state, (s) async {
      _state = await s.getState();
      notifyListeners();
    });
  }

  Future<void> _open(String id, {int? attempt}) async {
    await _drop();
    final device = _demoDevice;
    final link = device != null ? _DemoLink(device) : await connector(id);
    if (attempt != null && attempt != _abandoned) {
      // The connection arrived after the user gave up on it.
      unawaited(link.disconnect());
      throw const _Abandoned();
    }
    _link = link;
    final session = _session = Sh2Session(link.transport, onTraffic: _onTraffic);
    _events = session.events.listen(
      _onEvent,
      onDone: () {
        if (identical(_session, session) && _phase == HaloPhase.ready) {
          unawaited(_onLinkLost());
        }
      },
    );
  }

  /// The device went away while connected: close what is left and try again later.
  Future<void> _onLinkLost() async {
    _error = 'The SmartHalo disconnected';
    try {
      await _drop();
    } on Object catch (e) {
      // The link is gone either way; the phase must still move on.
      _note(LogKind.app, 'closing the link failed: $e');
    }
    if (_disposed) return;
    _setPhase(HaloPhase.disconnected);
    _attempt = 0;
    _scheduleRetry();
  }

  Future<void> _saveAndFinish(SavedHalo halo, {bool paired = false, bool recovered = false}) async {
    await _store.save(halo);
    _saved = halo;
    _candidate = null;
    _attempt = 0;
    _quietAttempts = 0;
    _justPaired = paired || recovered;
    _justRecovered = recovered;
    final session = _session!;
    _connectProgress = 1;
    _setPhase(HaloPhase.ready, clearError: true);
    // What the official app did on every connection: set the clock and re-send the alarm setup.
    await _run(HaloCommand.setup, (s) async {
      final versions = await s.getVersions();
      _firmware = versions.firmware;
      _bootloader = versions.bootloader;
      await s.transceive(Sh2Commands.localization(DateTime.now(), 'en'), step: 'localization');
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
      notifyListeners();
    });
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (identical(_session, session)) unawaited(refresh());
    });
  }

  void _onEvent(Uint8List raw) {
    _deviceEvents.add(raw);
    final current = _state;
    switch (DeviceEvent.parse(raw)) {
      case BatteryEvent e when current != null:
        _state = DeviceState(
          batteryPercent: e.percent,
          charging: current.charging,
          lightOn: current.lightOn,
          temperatureCelsius: e.temperatureCelsius,
          pluggedIn: e.pluggedIn,
        );
        notifyListeners();
      case LightEvent e when current != null:
        _state = DeviceState(
          batteryPercent: current.batteryPercent,
          charging: current.charging,
          lightOn: e.on,
          temperatureCelsius: current.temperatureCelsius,
          pluggedIn: current.pluggedIn,
        );
        notifyListeners();
      case TapEvent e:
        _taps.add(e);
        if (!captureTaps) unawaited(perform(shortcut(e.pattern)));
      default:
    }
  }

  void _onTraffic(Sh2Traffic kind, Uint8List message) {
    // The card requests arrive every second and would drown everything else.
    if (kind == Sh2Traffic.event && message.isNotEmpty && message[0] == 5) return;
    final hex = message.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
    _note(switch (kind) {
      Sh2Traffic.command => LogKind.command,
      Sh2Traffic.reply => LogKind.reply,
      Sh2Traffic.event => LogKind.event,
    }, hex);
  }

  void _note(LogKind kind, String text) {
    if (_disposed) return;
    log.add(LogEntry(DateTime.now(), kind, text));
    if (log.length > 400) log.removeRange(0, log.length - 400);
    logTick.value++;
  }

  /// Runs [action] on the open session. Failures land in [error]; returns whether it succeeded.
  Future<bool> _run(HaloCommand what, Future<void> Function(Sh2Session) action) async {
    final session = _session;
    if (session == null || _phase != HaloPhase.ready) return false;
    try {
      await action(session);
      if (_error != null || _refused != null) {
        _error = null;
        _refused = null;
        notifyListeners();
      }
      return true;
    } on Object catch (e) {
      _error = _describe(e);
      _refused = e is Sh2CommandException ? what : null;
      _note(LogKind.app, '${what.label} failed: $_error');
      notifyListeners();
      return false;
    }
  }

  Future<void> _drop() async {
    _poll?.cancel();
    _poll = null;
    _progressOff?.cancel();
    _progressOff = null;
    final link = _link;
    final session = _session;
    _link = null;
    _session = null;
    await _events?.cancel();
    _events = null;
    await session?.close();
    await link?.disconnect();
  }

  void _progress(double value) {
    _connectProgress = value;
    notifyListeners();
  }

  void _setPhase(HaloPhase phase, {bool clearError = false}) {
    if (_phase != phase) _note(LogKind.app, phase.name);
    _phase = phase;
    if (clearError) {
      _error = null;
      _refused = null;
    }
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  static String _describe(Object e) => switch (e) {
    Sh2Exception() => e.message,
    TimeoutException() => 'The SmartHalo did not answer. Is it nearby and awake?',
    _ => e.toString(),
  };

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    unawaited(_drop());
    unawaited(_deviceEvents.close());
    unawaited(_taps.close());
    logTick.dispose();
    super.dispose();
  }
}

class _DemoLink implements HaloLink {
  _DemoLink(this.device);
  final MockDevice device;

  @override
  Sh2Transport get transport => device;

  @override
  Future<void> disconnect() => device.reboot(keepPower: true);
}

class _Abandoned implements Exception {
  const _Abandoned();
}
