import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// What the app remembers about the paired SmartHalo.
class SavedHalo {
  SavedHalo({
    required this.id,
    required this.name,
    required this.password,
    this.awaitingReboot = false,
    this.alarmArmed = false,
    this.tapCode = '',
    this.lightBrightness = 100,
    this.lightBlinking = false,
    this.blinkUnlocked = false,
    this.lightAuto = false,
    this.alarmVigilant = false,
    this.touchSounds = true,
  });

  factory SavedHalo.fromJson(Map<String, dynamic> json) => SavedHalo(
        id: json['id'] as String,
        name: json['name'] as String? ?? 'SmartHalo',
        password: json['password'] as String,
        awaitingReboot: json['awaitingReboot'] as bool? ?? false,
        alarmArmed: json['alarmArmed'] as bool? ?? false,
        tapCode: json['tapCode'] as String? ?? '',
        lightBrightness: json['lightBrightness'] as int? ?? 100,
        lightBlinking: json['lightBlinking'] as bool? ?? false,
        blinkUnlocked: json['blinkUnlocked'] as bool? ?? false,
        lightAuto: json['lightAuto'] as bool? ?? false,
        alarmVigilant: json['alarmVigilant'] as bool? ?? false,
        touchSounds: json['touchSounds'] as bool? ?? true,
      );

  /// Bluetooth address of the device.
  final String id;
  final String name;

  /// The 32-character password this app gave the device. There is no other copy.
  final String password;

  /// The password reset was sent and takes effect at the device's next boot.
  final bool awaitingReboot;
  final bool alarmArmed;

  /// Alarm tap code as letters S and L; empty when none was chosen.
  final String tapCode;

  /// Front light settings. The device forgets them when it restarts, so the app keeps them.
  final int lightBrightness;
  final bool lightBlinking;

  /// Whether this app already lifted the device's lock on blinking.
  final bool blinkUnlocked;

  /// The device switches the light itself: on while the bike moves.
  final bool lightAuto;

  /// The alarm reacts to lighter movement.
  final bool alarmVigilant;
  final bool touchSounds;

  SavedHalo copyWith({
    String? name,
    bool? awaitingReboot,
    bool? alarmArmed,
    String? tapCode,
    int? lightBrightness,
    bool? lightBlinking,
    bool? blinkUnlocked,
    bool? lightAuto,
    bool? alarmVigilant,
    bool? touchSounds,
  }) =>
      SavedHalo(
        id: id,
        name: name ?? this.name,
        password: password,
        awaitingReboot: awaitingReboot ?? this.awaitingReboot,
        alarmArmed: alarmArmed ?? this.alarmArmed,
        tapCode: tapCode ?? this.tapCode,
        lightBrightness: lightBrightness ?? this.lightBrightness,
        lightBlinking: lightBlinking ?? this.lightBlinking,
        blinkUnlocked: blinkUnlocked ?? this.blinkUnlocked,
        lightAuto: lightAuto ?? this.lightAuto,
        alarmVigilant: alarmVigilant ?? this.alarmVigilant,
        touchSounds: touchSounds ?? this.touchSounds,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'password': password,
        'awaitingReboot': awaitingReboot,
        'alarmArmed': alarmArmed,
        'tapCode': tapCode,
        'lightBrightness': lightBrightness,
        'lightBlinking': lightBlinking,
        'blinkUnlocked': blinkUnlocked,
        'lightAuto': lightAuto,
        'alarmVigilant': alarmVigilant,
        'touchSounds': touchSounds,
      };
}

/// A [HaloStore] that forgets everything when the app closes; used by the demo mode and tests.
class TransientHaloStore implements HaloStore {
  SavedHalo? halo;

  @override
  Future<SavedHalo?> load() async => halo;

  @override
  Future<void> save(SavedHalo halo) async => this.halo = halo;

  @override
  Future<void> clear() async => halo = null;
}

abstract interface class HaloStore {
  Future<SavedHalo?> load();
  Future<void> save(SavedHalo halo);
  Future<void> clear();
}

/// Keeps the paired device in the Android Keystore-backed secure storage.
class SecureHaloStore implements HaloStore {
  static const _key = 'halo';
  final _storage = const FlutterSecureStorage();

  @override
  Future<SavedHalo?> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    try {
      return SavedHalo.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> save(SavedHalo halo) => _storage.write(key: _key, value: jsonEncode(halo.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
