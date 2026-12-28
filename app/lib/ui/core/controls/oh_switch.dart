/// The on and off switch.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';

/// The 72 by 44 switch. [color] is the track when on: the beam for the light, go elsewhere.
class OhSwitch extends StatelessWidget {
  const OhSwitch({super.key, required this.value, required this.onChanged, this.color, this.label});

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? color;
  final String? label;

  void _toggle() {
    if (onChanged == null) return;
    unawaited(HapticFeedback.selectionClick());
    onChanged!(!value);
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final on = color ?? oh.go;
    final enabled = onChanged != null;
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: label,
      child: FocusableActionDetector(
        enabled: enabled,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _toggle();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              _toggle();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? _toggle : null,
          child: SizedBox(
            width: 72,
            height: 48,
            child: Center(
              child: Opacity(
                opacity: enabled ? 1 : 0.38,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: 72,
                  height: 44,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: value ? on : oh.raised,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: AnimatedAlign(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: value ? oh.onLit : oh.text3,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
