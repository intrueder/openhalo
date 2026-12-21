/// The frame of a screen: the page and the bar of an inner screen.
library;

import 'package:flutter/material.dart';

import '../controls/oh_button.dart';
import '../icons/oh_icons.dart';
import '../theme/tokens.dart';

/// A page: the void background, safe area, the screen margin of 24 and 28 at the top and bottom.
class OhPage extends StatelessWidget {
  const OhPage({super.key, required this.child, this.padded = true, this.scroll = false});

  final Widget child;
  final bool padded;

  /// Wraps [child] so that it scrolls when the text scale or a small screen needs it, and
  /// otherwise fills the height (so `Spacer` works).
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    Widget body = padded
        ? Padding(
            padding: const EdgeInsets.fromLTRB(Space.screen, 28, Space.screen, 28),
            child: child,
          )
        : child;
    if (scroll) {
      body = CustomScrollView(slivers: [SliverFillRemaining(hasScrollBody: false, child: body)]);
    }
    return Scaffold(
      backgroundColor: Oh.of(context).voidColor,
      body: SafeArea(child: body),
    );
  }
}

/// The 48-high bar of an inner screen: back, title, an optional action.
class OhBar extends StatelessWidget {
  const OhBar({super.key, required this.title, this.trailing, this.onBack});

  final String title;
  final Widget? trailing;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return SizedBox(
      height: 48,
      child: Transform.translate(
        offset: const Offset(-12, 0),
        child: Row(
          children: [
            OhIconButton(
              OhIcons.back,
              label: 'Back',
              onTap: onBack ?? () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(title, style: oh.heading, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
