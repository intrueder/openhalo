import '../core/settings.dart';

/// What a tap pattern on the device does.
enum HaloAction { none, horn, clock, battery, light }

/// The action the rider chose for each tap pattern, kept in the settings.
class TapShortcuts {
  TapShortcuts(this._settings);

  final AppSettings _settings;

  /// Tap patterns that can carry a shortcut. Two short taps belong to the firmware.
  static const patterns = ['s', 'l', 'sl', 'ls', 'll', 'sss', 'lll'];

  static const _defaults = {
    'l': HaloAction.light,
    'sl': HaloAction.horn,
    'ls': HaloAction.clock,
    'll': HaloAction.battery,
  };

  HaloAction actionFor(String pattern) {
    final stored = _settings.tapAction(pattern);
    return HaloAction.values.where((a) => a.name == stored).firstOrNull ??
        _defaults[pattern] ??
        HaloAction.none;
  }

  Future<void> set(String pattern, HaloAction action) =>
      _settings.setTapAction(pattern, action.name);
}
