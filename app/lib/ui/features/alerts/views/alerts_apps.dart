/// Choosing the apps whose messages make the ring pulse.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../alerts/alerts_controller.dart';
import '../../../../alerts/alerts_platform.dart';
import '../../../core/design_system.dart';
import '../../../core/theme/tokens.dart';
import '../widgets/alerts_style.dart';

/// The apps whose messages make the ring pulse. Message alerts are on exactly while at least
/// one app is picked: the list is the switch.
class AlertAppsScreen extends StatefulWidget {
  const AlertAppsScreen({super.key, required this.alerts});

  final AlertsController alerts;

  @override
  State<AlertAppsScreen> createState() => _AlertAppsScreenState();
}

class _AlertAppsScreenState extends State<AlertAppsScreen> {
  late final Future<List<InstalledApp>> _apps = widget.alerts.installedApps();

  Future<void> _setAllowed(InstalledApp app, bool allowed) async {
    final alerts = widget.alerts;
    await alerts.setAppAllowed(app.package, allowed);
    final wanted = alerts.allowedPackages.isNotEmpty;
    if (alerts.messagesEnabled != wanted) await alerts.setMessagesEnabled(wanted);
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return OhPage(
      padded: false,
      child: FutureBuilder<List<InstalledApp>>(
        future: _apps,
        builder: (context, snapshot) {
          final apps = snapshot.data ?? const <InstalledApp>[];
          final message = snapshot.hasError
              ? 'Android did not give the list of apps.'
              : !snapshot.hasData
              ? 'Looking for your apps…'
              : apps.isEmpty
              ? 'No apps found on this phone.'
              : null;
          return ListenableBuilder(
            listenable: widget.alerts,
            builder: (context, _) {
              final allowed = widget.alerts.allowedPackages;
              // Built row by row: a phone can hold hundreds of apps.
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(Space.screen, 28, Space.screen, 28),
                itemCount: apps.length + 1,
                itemBuilder: (context, i) {
                  if (i > 0) {
                    final app = apps[i - 1];
                    return _AppRow(
                      app: app,
                      allowed: allowed.contains(app.package),
                      onChanged: (on) => _setAllowed(app, on),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const OhBar(title: 'Choose apps'),
                      const SizedBox(height: 8),
                      Text(
                        "Only the app's name is read.",
                        style: oh.lead.copyWith(fontSize: 15, height: 1.5),
                      ),
                      const SizedBox(height: 16),
                      if (message != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 24),
                          child: Text(message, style: oh.note),
                        ),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _AppRow extends StatelessWidget {
  const _AppRow({required this.app, required this.allowed, required this.onChanged});

  final InstalledApp app;
  final bool allowed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final label = app.label.trim();
    return MergeSemantics(
      child: Semantics(
        toggled: allowed,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            unawaited(HapticFeedback.selectionClick());
            onChanged(!allowed);
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  // Android's icon for the app does not reach Flutter; its initial stands in.
                  ExcludeSemantics(
                    child: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: oh.raised),
                      child: Text(
                        label.isEmpty ? '' : String.fromCharCode(label.runes.first).toUpperCase(),
                        textScaler: TextScaler.noScaling,
                        style: oh.rowStrong.copyWith(color: allowed ? oh.text : oh.text2),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Text(label.isEmpty ? app.package : label, style: oh.rowTitle)),
                  const SizedBox(width: 14),
                  ExcludeSemantics(
                    child: IgnorePointer(
                      child: OhSwitch(value: allowed, onChanged: onChanged),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
