import 'package:flutter/material.dart';

import '../../../core/design_system.dart';
import '../../../core/theme/tokens.dart';
import 'flow_page.dart';

/// The pill that tells what the app is doing by itself: watching, trying again.
class StatusPanel extends StatelessWidget {
  const StatusPanel({
    super.key,
    required this.title,
    required this.detail,
    this.color,
    this.hollow = false,
  });

  final String title;
  final String detail;
  final Color? color;

  /// A ring instead of a lit dot: nothing is happening by itself.
  final bool hollow;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: OhPanel(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              if (hollow)
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: oh.text2, width: 1.5),
                  ),
                )
              else
                OhDot(color: color ?? oh.beam, size: 10),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: oh.button),
                    const SizedBox(height: 2),
                    Text(detail, style: oh.small),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The last failure, in the style of the refused-command card on Home. Stays until dismissed.
class FlowAlert extends StatelessWidget {
  const FlowAlert(this.message, {super.key, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return OhAlertCard(
      onDismiss: onDismiss,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(message, style: oh.explain.copyWith(color: oh.text)),
      ),
    );
  }
}

/// The body of a confirmation sheet: what happens, the action, and a way back.
class ConfirmSheet extends StatelessWidget {
  const ConfirmSheet({
    super.key,
    required this.title,
    required this.text,
    required this.confirm,
    required this.cancel,
  });

  final String title;
  final String text;
  final String confirm;
  final String cancel;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: oh.title),
        const SizedBox(height: 10),
        Text(text, style: oh.lead),
        const SizedBox(height: 24),
        OhButton(confirm, kind: OhButtonKind.danger, onTap: () => Navigator.of(context).pop(true)),
        const SizedBox(height: 6),
        OhButton(cancel, kind: OhButtonKind.quiet, onTap: () => Navigator.of(context).pop(false)),
      ],
    );
  }
}
