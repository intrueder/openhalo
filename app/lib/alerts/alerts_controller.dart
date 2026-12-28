import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sh2_core/sh2_core.dart';

import '../core/battery.dart' as battery;
import '../core/settings.dart';
import 'alerts_platform.dart';
import 'rain.dart';

enum _CallAlert {
  none,

  /// The device shows the call and rings.
  active,

  /// The phone still rings, but the rider tapped the device quiet.
  silenced,
}

/// Brings what happens on the phone to the SmartHalo (calls, messages, rain ahead) and what
/// happens on the SmartHalo to the phone (low battery, the ongoing notification).
///
/// Everything runs in the app's own process: nothing here keeps the app alive. Android can stop
/// it in the background, and the alerts stop with it. During a ride the location service of the
/// navigation keeps the process running.
class AlertsController extends ChangeNotifier {
  AlertsController({
    required this.device,
    required this.store,
    required this.phone,
    required this.notifications,
    required this.notifier,
    required this.weather,
    required this.permissions,
    required this.position,
    this.turnSource,
    this.nextTurnLine,
    this.ownPackage = 'io.github.intrueder.openhalo',
    this._now = DateTime.now,
  });

  final AlertsDevice device;
  final KeyValueStore store;
  final PhonePlatform phone;
  final NotificationPlatform notifications;
  final LocalNotifier notifier;
  final WeatherClient weather;
  final AlertPermissions permissions;
  final PositionProvider position;

  /// Notifies when [nextTurnLine] changes.
  final Listenable? turnSource;

  /// The instruction for the ongoing notification, such as "Turn right in 80 m"; null when not
  /// navigating.
  final String? Function()? nextTurnLine;

  /// Notifications of this app are never relayed to the device.
  final String ownPackage;
  final DateTime Function() _now;

  static const callText = 'Incoming call';

  /// The official app's ringtone, for as long as the device shows the call: about 30 seconds.
  static const callRepeat = 18;

  /// What the device's display holds.
  static const messageLength = 29;
  static const messageInterval = Duration(seconds: 5);
  static const duplicateWindow = Duration(seconds: 60);
  static const rainCheckInterval = Duration(minutes: 1);
  static const rainFetchInterval = Duration(minutes: 10);

  /// A forecast older than this says nothing about the next hour.
  static const rainForecastLife = Duration(minutes: 30);
  static const lowBatteryPercent = battery.lowBatteryPercent;
  static const veryLowBatteryPercent = 10;

  /// The battery has to rise above this before the next low-battery warning.
  static const batteryRearmPercent = 30;

  static const _callsKey = 'alerts.calls';
  static const _messagesKey = 'alerts.messages';
  static const _rainKey = 'alerts.rain';
  static const _lowBatteryKey = 'alerts.lowBattery';
  static const _ongoingKey = 'alerts.ongoing';
  static const _appsKey = 'alerts.apps';

  bool get callsEnabled => _flag(_callsKey, false);
  bool get messagesEnabled => _flag(_messagesKey, false);

  /// Off unless the user asks: it sends the rounded position to Open-Meteo.
  bool get rainEnabled => _flag(_rainKey, false);
  bool get lowBatteryEnabled => _flag(_lowBatteryKey, true);
  bool get ongoingEnabled => _flag(_ongoingKey, true);

  Future<void> setCallsEnabled(bool on) => _setFlag(_callsKey, on);
  Future<void> setMessagesEnabled(bool on) => _setFlag(_messagesKey, on);

  Future<void> setRainEnabled(bool on) async {
    if (!on) {
      _forecast = _forecastAt = _lastFetch = null;
      _rainWatch = RainWatch();
    }
    await _setFlag(_rainKey, on);
  }

  Future<void> setLowBatteryEnabled(bool on) async {
    await _setFlag(_lowBatteryKey, on);
    if (!on) await notifier.cancelLowBattery();
  }

  Future<void> setOngoingEnabled(bool on) => _setFlag(_ongoingKey, on);

  /// The phone-state permission, for calls.
  bool get phoneGranted => _phoneGranted;
  bool _phoneGranted = false;

  /// The permission to post notifications, for low battery and the ongoing notification.
  bool get notificationsGranted => _notificationsGranted;
  bool _notificationsGranted = false;

  /// Android's notification-listener access, for messages.
  bool get notificationAccessGranted => _accessGranted;
  bool _accessGranted = false;

  /// Apps whose notifications go to the device. Empty until the user picks some.
  Set<String> get allowedPackages {
    final cached = _allowedPackages;
    if (cached != null) return {...cached};
    final saved = store.read(_appsKey);
    if (saved == null) {
      _allowedPackages = const {};
      return {};
    }
    try {
      final decoded = jsonDecode(saved);
      if (decoded is List) {
        final set = {
          for (final item in decoded)
            if (item is String) item,
        };
        _allowedPackages = set;
        return {...set};
      }
    } on FormatException {
      // Corrupted preference: fall back to empty rather than crashing.
    }
    _allowedPackages = const {};
    return {};
  }

  Set<String>? _allowedPackages;

  /// The device shows an incoming call right now.
  bool get ringing => _call == _CallAlert.active;
  _CallAlert _call = _CallAlert.none;

  /// The next rain within the hour; null when dry, unknown or [rainEnabled] is off.
  RainOutlook? get rain => rainEnabled ? _freshForecast?.outlook(_now()) : null;

  /// Minutes until [rain] starts; 0 when it rains now.
  int? get rainMinutes => rain?.minutes;

  /// The device's battery went to 20 % or less and has not been above 30 % since.
  bool get lowBattery => _batteryWarnings > 0;

  /// Thresholds already warned about: 1 after 20 %, 2 after 10 %.
  int _batteryWarnings = 0;

  StreamSubscription<Uint8List>? _events;
  StreamSubscription<CallState>? _calls;
  StreamSubscription<PostedNotification>? _posted;
  Timer? _rainTimer;
  bool _checkingRain = false;
  RainForecast? _forecast;
  DateTime? _forecastAt;
  DateTime? _lastFetch;
  RainWatch _rainWatch = RainWatch();
  ({DateTime time, String text})? _lastMessage;
  ({String title, String body, String actionLabel})? _ongoing;

  /// Call once, after the settings are loaded. Reads the permissions and starts what is enabled.
  Future<void> start() async {
    await notifier.init(onToggleLight: () => device.setLight(!device.lightOn));
    // One left by a process that Android stopped would still say "connected".
    await notifier.cancelOngoing();
    _events = device.events.listen(_onDeviceEvent);
    device.addListener(_sync);
    turnSource?.addListener(_syncOngoing);
    await refreshPermissions();
  }

  /// Reads the permissions again. Call it when the app comes back to the foreground: the user
  /// may have changed them in Android's settings.
  Future<void> refreshPermissions() async {
    _phoneGranted = await permissions.phoneGranted();
    _notificationsGranted = await permissions.notificationsGranted();
    _accessGranted = await notifications.accessGranted();
    _changed();
  }

  Future<bool> requestPhonePermission() async {
    _phoneGranted = await permissions.requestPhone();
    _changed();
    return _phoneGranted;
  }

  Future<bool> requestNotificationPermission() async {
    _notificationsGranted = await permissions.requestNotifications();
    _changed();
    return _notificationsGranted;
  }

  /// Opens Android's page for notification access. The result arrives with [refreshPermissions].
  Future<void> openNotificationAccessSettings() => notifications.openAccessSettings();

  /// Apps the user can pick for message alerts.
  Future<List<InstalledApp>> installedApps() => notifications.launchableApps();

  Future<void> setAppAllowed(String package, bool allowed) async {
    final apps = allowedPackages;
    allowed ? apps.add(package) : apps.remove(package);
    _allowedPackages = apps;
    await store.write(_appsKey, jsonEncode(apps.toList()..sort()));
    notifyListeners();
  }

  /// Looks at the forecast, fetching a new one when the last is 10 minutes old, and alerts the
  /// rider once per spell of rain. Runs every minute while rain alerts are on and the device is
  /// connected.
  Future<void> checkRain() async {
    if (!_rainWanted || _checkingRain) return;
    _checkingRain = true;
    try {
      final last = _lastFetch;
      if (last == null || _now().difference(last) >= rainFetchInterval) await _fetchForecast();
      final forecast = _freshForecast;
      // No forecast is not a dry forecast. During a call the display is taken: the next check
      // alerts.
      if (!_rainWanted || forecast == null || ringing) return;
      final minutes = forecast.outlook(_now())?.minutes;
      if (_rainWatch.shouldAlert(minutes, _now())) {
        await device.send([Sh2Commands.rainAlert('Rain in $minutes min')]);
      }
      notifyListeners();
    } finally {
      _checkingRain = false;
    }
  }

  Future<void> _fetchForecast() async {
    ({double latitude, double longitude})? at;
    try {
      at = await position();
    } on Object {
      at = null;
    }
    if (at == null) return;
    // Also after a failure, so that a broken connection is not tried every minute.
    _lastFetch = _now();
    final fresh = await weather.forecast(latitude: at.latitude, longitude: at.longitude);
    if (fresh == null) return;
    _forecast = fresh;
    _forecastAt = _now();
  }

  RainForecast? get _freshForecast {
    final fetched = _forecastAt;
    return fetched != null && _now().difference(fetched) <= rainForecastLife ? _forecast : null;
  }

  bool get _rainWanted => device.connected && rainEnabled;

  bool _flag(String key, bool fallback) => store.readBool(key, fallback: fallback);

  Future<void> _setFlag(String key, bool on) async {
    await store.writeBool(key, on);
    _changed();
  }

  void _changed() {
    _sync();
    notifyListeners();
  }

  /// Brings the listeners and notifications in line with the flags, the permissions and the
  /// connection.
  void _sync() {
    final connected = device.connected;

    final wantCalls = connected && callsEnabled && _phoneGranted;
    if (wantCalls && _calls == null) {
      _calls = phone.callStates().listen(
        _onCallState,
        onError: (Object _) {
          // The permission was taken away.
          _calls = null;
          _phoneGranted = false;
          _endCall();
          notifyListeners();
        },
      );
    } else if (!wantCalls && _calls != null) {
      unawaited(_calls!.cancel());
      _calls = null;
      _endCall();
    }

    final wantMessages = connected && messagesEnabled && _accessGranted;
    if (wantMessages && _posted == null) {
      _posted = notifications.posted().listen(_onPosted);
    } else if (!wantMessages && _posted != null) {
      unawaited(_posted!.cancel());
      _posted = null;
    }

    if (_rainWanted && _rainTimer == null) {
      _rainTimer = Timer.periodic(rainCheckInterval, (_) => checkRain());
      unawaited(checkRain());
    } else if (!_rainWanted && _rainTimer != null) {
      _rainTimer!.cancel();
      _rainTimer = null;
    }

    final battery = device.batteryPercent;
    if (connected && battery != null) _onBattery(battery);

    _syncOngoing();
  }

  void _onDeviceEvent(Uint8List message) {
    switch (DeviceEvent.parse(message)) {
      case TapEvent(pattern: 's') when ringing:
        _call = _CallAlert.silenced;
        unawaited(device.send(_callOff));
        notifyListeners();
      case BatteryEvent(:final percent):
        _onBattery(percent);
      default:
    }
  }

  static List<Uint8List> get _callOff => [Sh2Commands.notificationOff(), Sh2Commands.stopSound()];

  void _onCallState(CallState state) {
    if (state != CallState.ringing) {
      _endCall();
    } else if (_call == _CallAlert.none) {
      _call = _CallAlert.active;
      unawaited(
        device.send([
          Sh2Commands.incomingCall(callText),
          Sh2Commands.playSound(Sh2Commands.callTrack, volume: 50, repeat: callRepeat),
        ]),
      );
      notifyListeners();
    }
  }

  void _endCall() {
    final wasRinging = ringing;
    _call = _CallAlert.none;
    if (!wasRinging) return;
    unawaited(device.send(_callOff));
    notifyListeners();
  }

  void _onPosted(PostedNotification n) {
    if (n.package == ownPackage || !allowedPackages.contains(n.package)) return;
    // A call owns the display until it ends.
    if (n.ongoing || n.groupSummary || n.silent || ringing) return;
    // The app's name and nothing else: who wrote, and what, stays on the phone.
    final text = String.fromCharCodes(n.appLabel.runes.take(messageLength));
    final time = _now();
    if (_lastMessage case final last?) {
      final since = time.difference(last.time);
      // Apps post a notification again whenever they update it, and one glance per app a minute is enough.
      if (since < messageInterval || (text == last.text && since < duplicateWindow)) return;
    }
    _lastMessage = (time: time, text: text);
    unawaited(device.send([Sh2Commands.notification(icon: NotificationIcon.message, text: text)]));
  }

  void _onBattery(int percent) {
    final before = _batteryWarnings;
    if (percent > batteryRearmPercent) {
      _batteryWarnings = 0;
      if (before > 0) unawaited(notifier.cancelLowBattery());
    } else if (percent <= veryLowBatteryPercent) {
      _batteryWarnings = 2;
    } else if (percent <= lowBatteryPercent && before == 0) {
      _batteryWarnings = 1;
    }
    if (_batteryWarnings == before) return;
    if (_batteryWarnings > before && lowBatteryEnabled && _notificationsGranted) {
      unawaited(
        notifier.showLowBattery(
          title: 'SmartHalo battery at $percent %',
          body: 'Plug it in when you can.',
        ),
      );
    }
    notifyListeners();
  }

  void _syncOngoing() {
    final show = device.connected && ongoingEnabled && _notificationsGranted;
    final battery = device.batteryPercent;
    final light = device.lightOn;
    final content = show
        ? (
            title: battery == null ? device.name : '${device.name} · $battery%',
            body:
                nextTurnLine?.call() ?? (light ? 'Connected. Light on.' : 'Connected. Light off.'),
            actionLabel: light ? 'Light off' : 'Light on',
          )
        : null;
    if (content == _ongoing) return;
    _ongoing = content;
    if (content == null) {
      unawaited(notifier.cancelOngoing());
    } else {
      unawaited(
        notifier.showOngoing(
          title: content.title,
          body: content.body,
          actionLabel: content.actionLabel,
        ),
      );
    }
  }

  @override
  void dispose() {
    device.removeListener(_sync);
    turnSource?.removeListener(_syncOngoing);
    unawaited(_events?.cancel());
    unawaited(_calls?.cancel());
    unawaited(_posted?.cancel());
    _rainTimer?.cancel();
    super.dispose();
  }
}
