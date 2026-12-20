part of 'pairing_flow.dart';

// Icons of the pairing flow that `OhIcons` lacks.
const _iconBluetooth = '<path d="M7.5 7.5l9 9-4.5 4V3.5l4.5 4-9 9"/>';
const _iconBluetoothOff = '$_iconBluetooth<path d="M3 3l18 18"/>';
const _iconPin =
    '<path d="M12 21s-6.5-5.6-6.5-10.5a6.5 6.5 0 0113 0C18.5 15.4 12 21 12 21z"/>'
    '<circle cx="12" cy="10.5" r="2.2"/>';
const _iconLock =
    '<rect x="5" y="11" width="14" height="9" rx="2.5"/><path d="M8 11V8a4 4 0 018 0v3"/>';

/// The type sizes of the pairing steps that the shared styles do not name.
extension _PairingType on Oh {
  /// The headline of a step: 34, or 30 where the step has more to say.
  TextStyle display([double size = 34]) =>
      title.copyWith(fontSize: size, height: size >= 34 ? 1.1 : 1.12, letterSpacing: -0.02 * size);

  /// The paragraph under a headline: between text and text-2 (#C9D1D9 in the dark theme).
  TextStyle get lead => body.copyWith(color: Color.lerp(text, text2, 0.55));
  TextStyle get note => body.copyWith(fontSize: 14, height: 1.5, color: text2);
  TextStyle get explain => body.copyWith(fontSize: 15, height: 1.45, color: text2);
  TextStyle get fine => small.copyWith(color: text3);
  TextStyle get strong => heading.copyWith(letterSpacing: 0);
}

/// One step of the flow: content from the top, the actions pinned to the bottom, and the last
/// failure just above them. Scrolls when a large text size or a small phone needs it.
class _FlowPage extends StatelessWidget {
  const _FlowPage({required this.children, this.actions = const [], this.alert});

  final List<Widget> children;
  final List<Widget> actions;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    return OhPage(
      scroll: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...children,
          const Spacer(),
          const SizedBox(height: 16),
          if (alert != null) Padding(padding: const EdgeInsets.only(bottom: 14), child: alert),
          ...actions,
        ],
      ),
    );
  }
}

/// The halo of a step, centred, [top] below what precedes it.
class _HaloBlock extends StatelessWidget {
  const _HaloBlock({required this.size, required this.top, required this.scene, this.child});

  final double size;
  final double top;
  final HaloScene scene;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Center(
        child: HaloSlot(size: size, scene: scene, child: child),
      ),
    );
  }
}

/// A headline and its paragraph.
class _Words extends StatelessWidget {
  const _Words(
    this.headline,
    this.text, {
    this.top = 56,
    this.size = 34,
    this.gap = 14,
    this.note,
    this.centered = false,
  });

  final String headline;
  final String text;
  final double top;
  final double size;
  final double gap;

  /// A quieter second paragraph: what happens without this.
  final String? note;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final align = centered ? TextAlign.center : TextAlign.start;
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Column(
        crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(headline, style: oh.display(size), textAlign: align),
          ),
          SizedBox(height: gap),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: centered ? 320 : double.infinity),
            child: Text(text, style: oh.lead, textAlign: align),
          ),
          if (note != null) ...[
            SizedBox(height: gap),
            Text(note!, style: oh.note, textAlign: align),
          ],
        ],
      ),
    );
  }
}

/// "1/3" inside the halo: where the recovery stands.
class _Fraction extends StatelessWidget {
  const _Fraction(this.done, {required this.size});

  final int done;
  final double size;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Text.rich(
      TextSpan(
        text: '$done',
        style: oh.num(size),
        children: [
          TextSpan(
            text: '/3',
            style: oh.num(size, color: oh.text3),
          ),
        ],
      ),
      maxLines: 1,
      softWrap: false,
      semanticsLabel: 'Step $done of 3 done',
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
    );
  }
}

/// The pill that tells what the app is doing by itself: watching, trying again.
class _StatusPanel extends StatelessWidget {
  const _StatusPanel({required this.title, required this.detail, this.color, this.hollow = false});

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
class _Alert extends StatelessWidget {
  const _Alert(this.message, {required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 8, 6, 8),
        decoration: BoxDecoration(
          color: oh.raised,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: oh.stop, width: 2),
        ),
        child: Row(
          children: [
            OhIcon(OhIcons.warning, size: 26, stroke: 2, color: oh.stop),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(message, style: oh.explain.copyWith(color: oh.text)),
              ),
            ),
            OhIconButton(OhIcons.close, label: 'Dismiss', onTap: onDismiss),
          ],
        ),
      ),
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

/// A numbered or pictured explanation: a mark on the left, a title and a sentence.
class _Point extends StatelessWidget {
  const _Point({required this.mark, required this.title, required this.text});

  final Widget mark;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        mark,
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: oh.strong),
              const SizedBox(height: 4),
              Text(text, style: oh.explain),
            ],
          ),
        ),
      ],
    );
  }
}

/// The body of a confirmation sheet: what happens, the action, and a way back.
class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({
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
