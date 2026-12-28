/// Buttons: the icon button and the pill button with its kinds.
library;

import 'package:flutter/material.dart';

import '../icons/oh_icons.dart';
import '../theme/tokens.dart';
import 'pressable.dart';

/// A 48 touch target around a 24 icon.
class OhIconButton extends StatelessWidget {
  const OhIconButton(this.icon, {super.key, required this.label, required this.onTap, this.color});

  final String icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: FocusableActionDetector(
        enabled: enabled,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onTap?.call();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Opacity(
            opacity: enabled ? 1 : 0.38,
            child: SizedBox.square(
              dimension: 48,
              child: Center(child: OhIcon(icon, color: color ?? Oh.of(context).text2)),
            ),
          ),
        ),
      ),
    );
  }
}

enum OhButtonKind { primary, secondary, quiet, danger }

/// A pill. Primary is the one action of a screen; quiet is a text link with a full touch target.
class OhButton extends StatelessWidget {
  const OhButton(
    this.label, {
    super.key,
    required this.onTap,
    this.kind = OhButtonKind.primary,
    this.icon,
    this.height,
  });

  final String label;
  final VoidCallback? onTap;
  final OhButtonKind kind;
  final String? icon;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final (bg, fg) = switch (kind) {
      OhButtonKind.primary => (oh.text, oh.voidColor),
      OhButtonKind.secondary => (oh.raised, oh.text),
      OhButtonKind.quiet => (Colors.transparent, oh.text2),
      OhButtonKind.danger => (oh.raised, oh.stop),
    };
    final h = height ?? (kind == OhButtonKind.quiet ? 52.0 : 60.0);
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Pressable(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? 0.38 : 1,
          child: Container(
            constraints: BoxConstraints(minHeight: h),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(h / 2)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  OhIcon(icon!, color: fg, size: 22),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: (kind == OhButtonKind.quiet ? oh.body.copyWith(fontSize: 15) : oh.button)
                        .copyWith(color: fg),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
