/// A row of a list or a sheet.
library;

import 'package:flutter/material.dart';

import '../controls/oh_switch.dart';
import '../icons/oh_icons.dart';
import '../theme/tokens.dart';

/// A row of a list or a sheet: title, optional detail under it, and something on the right.
class OhRow extends StatelessWidget {
  const OhRow({
    super.key,
    required this.title,
    this.detail,
    this.value,
    this.leading,
    this.trailing,
    this.onTap,
    this.strong = false,
    this.minHeight = 54,
    this.color,
  });

  /// A row with a switch on the right; tapping anywhere toggles it.
  factory OhRow.toggle({
    Key? key,
    required String title,
    String? detail,
    required bool value,
    required ValueChanged<bool>? onChanged,
    Color? color,
    bool strong = false,
  }) => OhRow(
    key: key,
    title: title,
    detail: detail,
    strong: strong,
    minHeight: 64,
    onTap: onChanged == null ? null : () => onChanged(!value),
    trailing: ExcludeSemantics(
      child: IgnorePointer(
        child: OhSwitch(value: value, onChanged: onChanged, color: color),
      ),
    ),
  );

  final String title;
  final String? detail;

  /// Short text on the right, before the chevron.
  final String? value;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool strong;
  final double minHeight;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 14)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: (strong ? oh.rowTitleStrong : oh.rowTitle).copyWith(color: color),
                      ),
                      if (detail != null) ...[
                        const SizedBox(height: 2),
                        Text(detail!, style: oh.small),
                      ],
                    ],
                  ),
                ),
                if (value != null) ...[
                  const SizedBox(width: 14),
                  // Half the screen at most, so that a long value wraps instead of pushing the row wider.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
                    child: Text(
                      value!,
                      textAlign: TextAlign.end,
                      style: oh.body.copyWith(fontSize: 15, color: oh.text2),
                    ),
                  ),
                ],
                if (trailing != null) ...[const SizedBox(width: 14), trailing!],
                if (trailing == null && onTap != null) ...[
                  const SizedBox(width: 14),
                  OhIcon(OhIcons.chevron, size: 20, stroke: 2, color: oh.text2),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
