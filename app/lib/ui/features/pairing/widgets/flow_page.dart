import 'package:flutter/material.dart';

import '../../../core/design_system.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/halo/halo_widgets.dart';
import '../../../core/theme/tokens.dart';

// Icons of the pairing flow that `OhIcons` lacks.
const pairingIconBluetooth = '<path d="M7.5 7.5l9 9-4.5 4V3.5l4.5 4-9 9"/>';
const pairingIconBluetoothOff = '$pairingIconBluetooth<path d="M3 3l18 18"/>';
const pairingIconLock =
    '<rect x="5" y="11" width="14" height="9" rx="2.5"/><path d="M8 11V8a4 4 0 018 0v3"/>';

/// The type sizes of the pairing steps that the shared styles do not name.
extension PairingType on Oh {
  /// The headline of a step: 34, or 30 where the step has more to say.
  TextStyle display(double size) => headline(size, height: size >= 34 ? 1.1 : 1.12);

  TextStyle get explain => body.copyWith(fontSize: 15, height: 1.45, color: text2);
  TextStyle get fine => small.copyWith(color: text3);
  TextStyle get strong => heading.copyWith(letterSpacing: 0);
}

/// One step of the flow: content from the top, the actions pinned to the bottom, and the last
/// failure just above them. Scrolls when a large text size or a small phone needs it.
class FlowPage extends StatelessWidget {
  const FlowPage({super.key, required this.children, this.actions = const [], this.alert});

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
class FlowHalo extends StatelessWidget {
  const FlowHalo({
    super.key,
    required this.size,
    required this.top,
    required this.scene,
    this.child,
  });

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
class FlowWords extends StatelessWidget {
  const FlowWords(
    this.headline,
    this.text, {
    super.key,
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

/// A numbered or pictured explanation: a mark on the left, a title and a sentence.
class FlowPoint extends StatelessWidget {
  const FlowPoint({super.key, required this.mark, required this.title, required this.text});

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
