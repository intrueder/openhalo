/// The card that reports a failure and stays until it is dismissed.
library;

import 'package:flutter/material.dart';

import '../controls/oh_button.dart';
import '../icons/oh_icons.dart';
import '../theme/tokens.dart';

/// A failure: a warning sign, the message, a close button, and optional actions below. Framed in
/// the alarm colour and announced to screen readers when it appears.
///
/// The defaults give the compact one-line card; a card with a title and actions passes a wider
/// [padding], [CrossAxisAlignment.start] and a [dismissOffset] that tucks the close button into
/// the corner.
class OhAlertCard extends StatelessWidget {
  const OhAlertCard({
    super.key,
    required this.child,
    required this.onDismiss,
    this.footer,
    this.padding = const EdgeInsets.fromLTRB(20, 8, 6, 8),
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.iconPadding = EdgeInsets.zero,
    this.dismissOffset = Offset.zero,
  });

  /// The message, between the warning sign and the close button.
  final Widget child;
  final VoidCallback? onDismiss;

  /// Actions under the message, 14 below it.
  final Widget? footer;
  final EdgeInsetsGeometry padding;
  final CrossAxisAlignment crossAxisAlignment;
  final EdgeInsetsGeometry iconPadding;

  /// Moves the close button without taking room from the message.
  final Offset dismissOffset;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    Widget icon = OhIcon(OhIcons.warning, size: 26, stroke: 2, color: oh.stop);
    if (iconPadding != EdgeInsets.zero) icon = Padding(padding: iconPadding, child: icon);
    Widget dismiss = OhIconButton(OhIcons.close, label: 'Dismiss', onTap: onDismiss);
    if (dismissOffset != Offset.zero) {
      dismiss = Transform.translate(offset: dismissOffset, child: dismiss);
    }
    final row = Row(
      crossAxisAlignment: crossAxisAlignment,
      children: [
        icon,
        const SizedBox(width: 14),
        Expanded(child: child),
        dismiss,
      ],
    );
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: oh.raised,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: oh.stop, width: 2),
        ),
        child: footer == null
            ? row
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [row, const SizedBox(height: 14), footer!],
              ),
      ),
    );
  }
}
