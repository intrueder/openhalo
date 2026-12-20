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

/// Choices the user made that apply to the whole app. Features with their own settings keep
/// them in their own classes, on the same [store].
class AppSettings extends ChangeNotifier {
  AppSettings(this.store);

  final KeyValueStore store;

  bool getBool(String key, {bool fallback = false}) => switch (store.read(key)) {
    '1' => true,
    '0' => false,
    _ => fallback,
  };
  int getInt(String key, {int fallback = 0}) => int.tryParse(store.read(key) ?? '') ?? fallback;
  String getString(String key, {String fallback = ''}) => store.read(key) ?? fallback;

  Future<void> setBool(String key, bool value) => _set(key, value ? '1' : '0');
  Future<void> setInt(String key, int value) => _set(key, '$value');
  Future<void> setString(String key, String value) => _set(key, value);

  Future<void> _set(String key, String value) async {
    await store.write(key, value);
    notifyListeners();
  }

  /// Kilometres and metres; otherwise miles and feet, on the phone and on the device.
  bool get metric => getBool('metric', fallback: true);
  set metric(bool value) => setBool('metric', value);

  bool get is24h => getBool('is24h', fallback: true);
  set is24h(bool value) => setBool('is24h', value);

  ThemeMode get themeMode => ThemeMode.values[getInt('theme').clamp(0, 2)];
  set themeMode(ThemeMode value) => setInt('theme', value.index);

  /// Live log and demo mode are shown under About; five taps on the version switch them on.
  bool get developerTools => getBool('developerTools');
  set developerTools(bool value) => setBool('developerTools', value);

  bool get onboarded => getBool('onboarded');
  set onboarded(bool value) => setBool('onboarded', value);
}
