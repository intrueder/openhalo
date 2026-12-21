import 'package:flutter/services.dart';

/// The phone's vibrations; replaced in tests to count them.
class Haptics {
  const Haptics();

  Future<void> heavy() => HapticFeedback.heavyImpact();
  Future<void> medium() => HapticFeedback.mediumImpact();
  Future<void> light() => HapticFeedback.lightImpact();
  Future<void> long() => HapticFeedback.vibrate();
  Future<void> click() => HapticFeedback.selectionClick();
}
