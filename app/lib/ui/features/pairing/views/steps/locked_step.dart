import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system.dart';
import '../../../../core/halo/halo_scene.dart';
import '../../../../core/theme/tokens.dart';
import '../../widgets/flow_page.dart';

/// The device holds a password nobody has any more: explain, and ask before erasing it.
class LockedStep extends StatefulWidget {
  const LockedStep({
    super.key,
    required this.onErase,
    required this.onPassword,
    required this.onLeave,
    this.alert,
  });

  final VoidCallback onErase;
  final VoidCallback onPassword;
  final VoidCallback onLeave;
  final Widget? alert;

  @override
  State<LockedStep> createState() => _LockedStepState();
}

class _LockedStepState extends State<LockedStep> {
  bool _mine = false;

  Widget _step(Oh oh, String n, String what, String howLong, {bool now = false}) {
    final color = now ? oh.text : oh.text2;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 14),
          child: Text(n, style: oh.strong.copyWith(color: color)),
        ),
        const SizedBox(width: 14),
        Expanded(child: Text(what, style: now ? oh.button.copyWith(fontSize: 15) : oh.explain)),
        const SizedBox(width: 8),
        Text(howLong, style: oh.explain),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return FlowPage(
      alert: widget.alert,
      actions: [
        _Confirm(
          'This is my own SmartHalo',
          value: _mine,
          onChanged: (value) => setState(() => _mine = value),
        ),
        const SizedBox(height: 14),
        _DangerPill('Erase the old pairing', onTap: _mine ? widget.onErase : null),
        const SizedBox(height: 14),
        Text(
          "This can't be undone, and it is the only way forward.",
          style: oh.fine,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: OhButton(
                'I have the password',
                kind: OhButtonKind.quiet,
                onTap: widget.onPassword,
              ),
            ),
            Expanded(
              child: OhButton('Not now', kind: OhButtonKind.quiet, onTap: widget.onLeave),
            ),
          ],
        ),
      ],
      children: [
        const OhCaps('Recovery · step 1 of 3'),
        FlowHalo(
          size: 160,
          top: 24,
          scene: const HaloScene.off(),
          child: OhIcon(pairingIconLock, size: 44, stroke: 1.5, color: oh.text2),
        ),
        const FlowWords(
          'Connected, but still locked to the old app',
          'The password that unlocks it lived on servers that no longer exist. The way back in is to erase the old '
              'pairing and start fresh. Lights, alarm and navigation are untouched.',
          top: 28,
          size: 30,
          gap: 12,
        ),
        const SizedBox(height: 24),
        _step(oh, '1', 'Erase the old pairing', 'a second', now: true),
        const SizedBox(height: 12),
        _step(oh, '2', 'Restart the device by hand', 'up to a day'),
        const SizedBox(height: 12),
        _step(oh, '3', 'Come back and finish', 'a few seconds'),
      ],
    );
  }
}

/// The one filled red pill of the app: erasing the old pairing.
class _DangerPill extends StatelessWidget {
  const _DangerPill(this.label, {required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap == null
            ? null
            : () {
                unawaited(HapticFeedback.mediumImpact());
                onTap!();
              },
        child: Opacity(
          opacity: onTap == null ? 0.38 : 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: oh.stop, borderRadius: BorderRadius.circular(32)),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: oh.button.copyWith(fontSize: 17, color: oh.onLit),
            ),
          ),
        ),
      ),
    );
  }
}

/// A check box with its sentence; the whole line is the touch target.
class _Confirm extends StatelessWidget {
  const _Confirm(this.label, {required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      checked: value,
      container: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          unawaited(HapticFeedback.selectionClick());
          onChanged(!value);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: value ? oh.text : oh.voidColor,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: value ? oh.text : oh.text2, width: 2),
                ),
                child: value
                    ? OhIcon(OhIcons.check, size: 18, stroke: 2.5, color: oh.voidColor)
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(child: Text(label, style: oh.label.copyWith(fontSize: 16, height: 1.3))),
            ],
          ),
        ),
      ),
    );
  }
}
