import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/app_scope.dart';
import '../../../../core/version.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/halo/halo_widgets.dart';
import '../../../core/theme/tokens.dart';
import 'live_log_screen.dart';

/// What the app is, what leaves the phone, and whose work it stands on.
/// Five taps on the version show the developer tools: the live log and the demo mode.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  int _taps = 0;
  DateTime _lastTap = DateTime(0);

  void _tapVersion() {
    final now = DateTime.now();
    _taps = now.difference(_lastTap) < const Duration(seconds: 2) ? _taps + 1 : 1;
    _lastTap = now;
    if (_taps < 5) return;
    _taps = 0;
    final settings = AppScope.of(context).settings;
    unawaited(settings.setDeveloperTools(!settings.developerTools));
    unawaited(HapticFeedback.mediumImpact());
  }

  static const _projects = [
    ('open-rehalo', 'by cyberlynx33'),
    ('smarthalo-firmware', 'by smarthalo-community'),
  ];

  static const _services = [
    ('Places and maps', '© OpenStreetMap contributors'),
    ('Place search', 'Photon by Komoot'),
    ('Routes', 'Valhalla by FOSSGIS'),
    ('Weather', 'Open-Meteo'),
  ];

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final text = oh.lead.copyWith(fontSize: 14, height: 1.5);
    return OhPage(
      scroll: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OhBar(title: 'About'),
          const SizedBox(height: 16),
          Row(
            children: [
              const StaticHalo(size: 72, scene: HaloScene.progress(0.8, hue: HaloHue.beam)),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(header: true, child: Text('OpenHalo', style: oh.title)),
                    const SizedBox(height: 4),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _tapVersion,
                      child: Text(
                        'Version $appVersion · for SmartHalo 2',
                        style: oh.bodyMuted.copyWith(fontSize: 14, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'A free app made by owners, for owners. Independent, and not connected to the company that made '
            'the device.',
            style: text.copyWith(fontSize: 15),
          ),
          const SizedBox(height: 22),
          const OhCaps('What leaves your phone'),
          const SizedBox(height: 6),
          Text(
            'The words you type into place search, the two ends of a route, and your rough position for rain '
            'alerts. Nothing else. No account, no analytics.',
            style: text,
          ),
          const SizedBox(height: 22),
          const OhCaps('Standing on the shoulders of'),
          const SizedBox(height: 4),
          for (final (name, by) in _projects) OhRow(title: name, detail: by, minHeight: 60),
          const SizedBox(height: 18),
          const OhCaps('Fonts'),
          const SizedBox(height: 2),
          const OhRow(title: 'Instrument Sans', detail: 'SIL Open Font License', minHeight: 44),
          const OhRow(
            title: 'Barlow Semi Condensed',
            detail: 'SIL Open Font License',
            minHeight: 44,
          ),
          const SizedBox(height: 18),
          const OhCaps('Map data'),
          const SizedBox(height: 2),
          for (final (what, who) in _services) OhRow(title: what, detail: who, minHeight: 44),
          OhRow(
            title: 'Licences of the libraries used',
            minHeight: 48,
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const _LicencesScreen())),
          ),
          const _DeveloperTools(),
          const SizedBox(height: 24),
          const Spacer(),
          const FinePrint(
            'SmartHalo is a trademark of its owner, used only to say which device this works with.',
            center: true,
          ),
        ],
      ),
    );
  }
}

/// The live log and the demo mode, once switched on by tapping the version.
class _DeveloperTools extends StatelessWidget {
  const _DeveloperTools();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final halo = scope.halo;
    return ListenableBuilder(
      listenable: Listenable.merge([scope.settings, halo]),
      builder: (context, _) {
        if (!scope.settings.developerTools) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 18),
            const OhCaps('Developer'),
            const SizedBox(height: 2),
            OhRow(
              title: 'Live log',
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => const LiveLogScreen())),
            ),
            OhRow(
              title: halo.demo ? 'Leave demo mode' : 'Demo mode',
              onTap: () {
                // Home shows the demo, or what comes after it; the screens above it go.
                Navigator.of(context).popUntil((route) => route.isFirst);
                unawaited(halo.demo ? halo.exitDemo() : halo.startDemo());
              },
            ),
          ],
        );
      },
    );
  }
}

/// The licences the libraries registered, in the app's own style.
class _LicencesScreen extends StatefulWidget {
  const _LicencesScreen();

  @override
  State<_LicencesScreen> createState() => _LicencesScreenState();
}

class _LicencesScreenState extends State<_LicencesScreen> {
  late final Future<List<LicenseEntry>> _entries = LicenseRegistry.licenses.toList();

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return OhPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OhBar(title: 'Licences'),
          Expanded(
            child: FutureBuilder<List<LicenseEntry>>(
              future: _entries,
              builder: (context, snapshot) {
                final entries = snapshot.data;
                if (entries == null) return Center(child: Text('Reading…', style: oh.small));
                return ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        OhCaps(entries[i].packages.join(', ')),
                        const SizedBox(height: 6),
                        Text(
                          entries[i].paragraphs.map((p) => p.text).join('\n\n'),
                          style: oh.small,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
