import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/app_scope.dart';
import '../../../../halo/halo_controller.dart';
import '../../../../halo/tap_shortcuts.dart' show HaloAction;
import '../../../core/design_system.dart';
import '../../../core/theme/tokens.dart';

/// What each tap pattern on the device does.
class TapShortcutsScreen extends StatelessWidget {
  const TapShortcutsScreen({super.key});

  static const _names = {
    's': 'Short',
    'l': 'Long',
    'sl': 'Short, long',
    'ls': 'Long, short',
    'll': 'Long, long',
    'sss': 'Three short',
    'lll': 'Three long',
  };

  static String actionName(HaloAction action) => switch (action) {
    HaloAction.none => 'Nothing',
    HaloAction.horn => 'Horn',
    HaloAction.clock => 'Show clock',
    HaloAction.battery => 'Show battery',
    HaloAction.light => 'Toggle light',
  };

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final halo = AppScope.of(context).halo;
    return ListenableBuilder(
      listenable: halo,
      builder: (context, _) => OhPage(
        scroll: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const OhBar(title: 'Tap shortcuts'),
            const SizedBox(height: 8),
            Text(
              'A dot is a short tap, a bar a long one.',
              style: oh.lead.copyWith(fontSize: 15, height: 1.5),
            ),
            const SizedBox(height: 16),
            for (final pattern in HaloController.tapPatterns)
              _PatternRow(
                pattern: pattern,
                name: _names[pattern] ?? pattern,
                action: actionName(halo.shortcut(pattern)),
                onTap: () => _choose(context, halo, pattern),
              ),
            const _PatternRow(pattern: 'ss', name: 'Two short', action: 'Next card'),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Future<void> _choose(BuildContext context, HaloController halo, String pattern) {
    return showOhSheet<void>(
      context,
      builder: (sheet) {
        final oh = Oh.of(sheet);
        final current = halo.shortcut(pattern);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(_names[pattern] ?? pattern, style: oh.rowTitleStrong)),
                TapMarks(pattern),
              ],
            ),
            const SizedBox(height: 8),
            for (final action in HaloAction.values)
              OhRow(
                title: actionName(action),
                trailing: action == current
                    ? OhIcon(OhIcons.check, color: oh.go, label: 'Chosen')
                    : const SizedBox(width: 24),
                onTap: () {
                  unawaited(halo.setShortcut(pattern, action));
                  Navigator.of(sheet).pop();
                },
              ),
          ],
        );
      },
    );
  }
}

/// A pattern and what it does; [name] is read out by screen readers. Without [onTap] it is the
/// device's own, drawn muted.
class _PatternRow extends StatelessWidget {
  const _PatternRow({required this.pattern, required this.name, required this.action, this.onTap});

  final String pattern;
  final String name;
  final String action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final fixed = onTap == null;
    final style = oh.body.copyWith(fontSize: 15);
    return Semantics(
      button: !fixed,
      label: name,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ExcludeSemantics(child: TapMarks(pattern, color: fixed ? oh.text3 : null)),
                ),
              ),
              const SizedBox(width: 12),
              Text(action, style: style.copyWith(color: fixed ? oh.text3 : null)),
              const SizedBox(width: 12),
              if (fixed)
                const SizedBox(width: 20)
              else
                OhIcon(OhIcons.chevron, size: 20, stroke: 2, color: oh.text2),
            ],
          ),
        ),
      ),
    );
  }
}
