import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/app_scope.dart';
import '../../../../app/routes.dart';
import '../../../../core/settings.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_widgets.dart';
import '../../../core/theme/tokens.dart';
import 'about_screen.dart';
import 'device_screen.dart';
import 'display_tools_screen.dart';
import 'tap_shortcuts_screen.dart';

/// Where the app keeps "Vibrate before each turn"; the riding screen reads it.

/// Settings: the device, what it shows and does, and the choices for the app.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _themes = {
    ThemeMode.system: 'Same as the phone',
    ThemeMode.light: 'Light',
    ThemeMode.dark: 'Dark',
  };

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final halo = scope.halo;
    final settings = scope.settings;
    void push(WidgetBuilder builder) =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: builder));
    return ListenableBuilder(
      listenable: Listenable.merge([halo, settings]),
      builder: (context, _) {
        final battery = halo.state?.batteryPercent;
        final status = [
          halo.demo ? 'Simulated' : 'Connected',
          if (battery != null) '$battery%',
          if (halo.firmware != null) 'firmware ${halo.firmware}',
        ].join(' · ');
        Widget link(String title, AppRoute route) =>
            OhRow(title: title, onTap: () => context.open<void>(route));
        return OhPage(
          scroll: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const OhBar(title: 'Settings'),
              const SizedBox(height: 12),
              OhRow(
                leading: const StaticHalo(size: 52),
                title: halo.saved?.name ?? 'SmartHalo',
                detail: status,
                strong: true,
                minHeight: 76,
                onTap: () => push((_) => const DeviceScreen()),
              ),
              if (context.canOpen(AppRoute.ringCards)) link('Ring cards', AppRoute.ringCards),
              OhRow(title: 'Tap shortcuts', onTap: () => push((_) => const TapShortcutsScreen())),
              if (context.canOpen(AppRoute.alerts)) link('Alerts', AppRoute.alerts),
              if (context.canOpen(AppRoute.dailyGoal)) link('Daily goal', AppRoute.dailyGoal),
              if (context.canOpen(AppRoute.routes)) link('Routes', AppRoute.routes),
              OhRow(title: 'Display tools', onTap: () => push((_) => const DisplayToolsScreen())),
              const SizedBox(height: 20),
              const OhCaps('App'),
              const SizedBox(height: 12),
              OhSegments<bool>(
                options: const {true: 'Metric · km', false: 'Imperial · mi'},
                value: settings.metric,
                onChanged: settings.setMetric,
              ),
              const SizedBox(height: 8),
              OhRow.toggle(
                title: 'Vibrate before each turn',
                value: settings.turnVibration,
                onChanged: settings.setTurnVibration,
              ),
              OhRow.toggle(
                title: '24-hour clock',
                value: settings.is24h,
                onChanged: settings.setIs24h,
              ),
              OhRow(
                title: 'Theme',
                value: _themes[settings.themeMode],
                onTap: () => _chooseTheme(context, settings),
              ),
              OhRow(title: 'About and credits', onTap: () => push((_) => const AboutScreen())),
            ],
          ),
        );
      },
    );
  }

  Future<void> _chooseTheme(BuildContext context, AppSettings settings) {
    return showOhSheet<void>(
      context,
      builder: (sheet) {
        final oh = Oh.of(sheet);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Theme', style: oh.rowTitleStrong),
            const SizedBox(height: 8),
            for (final entry in _themes.entries)
              OhRow(
                title: entry.value,
                trailing: entry.key == settings.themeMode
                    ? OhIcon(OhIcons.check, color: oh.go, label: 'Chosen')
                    : const SizedBox(width: 24),
                onTap: () {
                  unawaited(settings.setThemeMode(entry.key));
                  Navigator.of(sheet).pop();
                },
              ),
          ],
        );
      },
    );
  }
}
