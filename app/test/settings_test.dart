import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/nav/data/map_tiles.dart';

void main() {
  // What 0.3.5 wrote for a user who changed every choice away from its default. An update must
  // read the same choices back, under the same keys and in the same encoding.
  const stored = {
    'metric': '0',
    'is24h': '0',
    'theme': '2',
    'developerTools': '1',
    'onboarded': '1',
    'turnVibration': '0',
    'map.look': 'standard',
    'map.headingUp': '1',
    'nav.style': 'road',
    'tap.sl': 'battery',
  };

  test('choices stored by an earlier version read back unchanged', () {
    final settings = AppSettings(MemoryStore()..values.addAll(stored));
    expect(settings.metric, isFalse);
    expect(settings.is24h, isFalse);
    expect(settings.themeMode, ThemeMode.dark);
    expect(settings.developerTools, isTrue);
    expect(settings.onboarded, isTrue);
    expect(settings.turnVibration, isFalse);
    expect(settings.mapLook, MapLook.standard);
    expect(settings.mapHeadingUp, isTrue);
    expect(settings.ridingStyle, 'road');
    expect(settings.tapAction('sl'), 'battery');
  });

  test('a fresh install has the defaults', () {
    final settings = AppSettings(MemoryStore());
    expect(settings.metric, isTrue);
    expect(settings.is24h, isTrue);
    expect(settings.themeMode, ThemeMode.system);
    expect(settings.developerTools, isFalse);
    expect(settings.onboarded, isFalse);
    expect(settings.turnVibration, isTrue);
    expect(settings.mapLook, MapLook.dim);
    expect(settings.mapHeadingUp, isFalse);
  });

  test('choices are written as earlier versions wrote them, and notify', () async {
    final store = MemoryStore();
    final settings = AppSettings(store);
    var notified = 0;
    settings.addListener(() => notified++);
    await settings.setMetric(false);
    await settings.setIs24h(false);
    await settings.setThemeMode(ThemeMode.dark);
    await settings.setDeveloperTools(true);
    await settings.setOnboarded(true);
    await settings.setTurnVibration(false);
    await settings.setMapLook(MapLook.standard);
    await settings.setMapHeadingUp(true);
    await settings.setRidingStyle('road');
    await settings.setTapAction('sl', 'battery');
    expect(store.values, stored);
    expect(notified, stored.length);
  });
}
