import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the app keeps small values that are not secret.
abstract interface class KeyValueStore {
  String? read(String key);
  Future<void> write(String key, String? value);
}

class MemoryStore implements KeyValueStore {
  final values = <String, String>{};

  @override
  String? read(String key) => values[key];

  @override
  Future<void> write(String key, String? value) async {
    value == null ? values.remove(key) : values[key] = value;
  }
}

class PrefsStore implements KeyValueStore {
  PrefsStore._(this._prefs);
  final SharedPreferences _prefs;

  static Future<PrefsStore> open() async => PrefsStore._(await SharedPreferences.getInstance());

  @override
  String? read(String key) => _prefs.getString(key);

  @override
  Future<void> write(String key, String? value) async {
    value == null ? await _prefs.remove(key) : await _prefs.setString(key, value);
  }
}

/// Booleans as the app stores them: '1' or '0'.
extension BoolValues on KeyValueStore {
  bool readBool(String key, {bool fallback = false}) => switch (read(key)) {
    '1' => true,
    '0' => false,
    _ => fallback,
  };

  Future<void> writeBool(String key, bool value) => write(key, value ? '1' : '0');
}

/// Choices the user made that apply to the whole app. Features with their own settings keep
/// them in their own classes, on the same [store], each under its own key prefix (`alerts.`,
/// `cards.`, `goal`, `map.`, `nav.`, `tap.`).
class AppSettings extends ChangeNotifier {
  AppSettings(this.store);

  final KeyValueStore store;

  // The stored names of the choices below. Changing one loses what users chose before.
  static const _metric = 'metric';
  static const _is24h = 'is24h';
  static const _theme = 'theme';
  static const _developerTools = 'developerTools';
  static const _onboarded = 'onboarded';
  static const _turnVibration = 'turnVibration';
  static const _tapPrefix = 'tap.';
  static const _ridingStyle = 'nav.style';

  bool getBool(String key, {bool fallback = false}) => store.readBool(key, fallback: fallback);
  int getInt(String key, {int fallback = 0}) => int.tryParse(store.read(key) ?? '') ?? fallback;
  String getString(String key, {String fallback = ''}) => store.read(key) ?? fallback;

  Future<void> setBool(String key, bool value) async {
    await store.writeBool(key, value);
    notifyListeners();
  }

  Future<void> setInt(String key, int value) => setString(key, '$value');

  Future<void> setString(String key, String value) async {
    await store.write(key, value);
    notifyListeners();
  }

  /// Kilometres and metres; otherwise miles and feet, on the phone and on the device.
  bool get metric => getBool(_metric, fallback: true);
  Future<void> setMetric(bool value) => setBool(_metric, value);

  bool get is24h => getBool(_is24h, fallback: true);
  Future<void> setIs24h(bool value) => setBool(_is24h, value);

  ThemeMode get themeMode => ThemeMode.values[getInt(_theme).clamp(0, 2)];
  Future<void> setThemeMode(ThemeMode value) => setInt(_theme, value.index);

  /// Live log and demo mode are shown under About; five taps on the version switch them on.
  bool get developerTools => getBool(_developerTools);
  Future<void> setDeveloperTools(bool value) => setBool(_developerTools, value);

  bool get onboarded => getBool(_onboarded);
  Future<void> setOnboarded(bool value) => setBool(_onboarded, value);

  /// The phone vibrates before each turn of a ride.
  bool get turnVibration => getBool(_turnVibration, fallback: true);
  Future<void> setTurnVibration(bool value) => setBool(_turnVibration, value);

  /// The name of the riding style chosen last, such as "road"; empty before the first choice.
  String get ridingStyle => getString(_ridingStyle);
  Future<void> setRidingStyle(String name) => setString(_ridingStyle, name);

  /// The name of the action chosen for a tap pattern, such as "horn"; empty when none was chosen.
  String tapAction(String pattern) => getString('$_tapPrefix$pattern');
  Future<void> setTapAction(String pattern, String action) =>
      setString('$_tapPrefix$pattern', action);
}
