import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../nav/format.dart';
import '../../nav/nav_controller.dart';
import '../../nav/routing.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets.dart';

/// Icons the navigation screens use that [OhIcons] lacks.
abstract final class NavIcons {
  static const go = '<path d="M12 20V5M6 11l6-6 6 6"/>';
  static const offline =
      '<path d="M2.5 9a14 14 0 0119 0M6 12.5a9 9 0 0112 0M9.5 16a4 4 0 015 0"/><path d="M4 3l16 18"/>';
  static const importFile =
      '<path d="M7 3h7l4 4v14H7z"/><path d="M14 3v4h4M12 11v6M9.5 14.5L12 17l2.5-2.5"/>';
  static const edit = '<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13 7l4 4"/>';
  static const layers = '<path d="M12 4l9 5-9 5-9-5z"/><path d="M3 14l9 5 9-5"/>';
}

/// Shrinks a little under a finger and ticks when tapped, like [OhButton].
class Press extends StatefulWidget {
  const Press({super.key, required this.child, required this.onTap, this.onLongPress});

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;

  void _set(bool down) {
    if (mounted && down != _down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapCancel: () => _set(false),
      onTapUp: (_) => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              unawaited(HapticFeedback.selectionClick());
              widget.onTap!();
            },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              unawaited(HapticFeedback.mediumImpact());
              widget.onLongPress!();
            },
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: Duration(milliseconds: still ? 0 : 140),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// The green pill that starts a ride: the one saturated control of a navigation screen.
class GoButton extends StatelessWidget {
  const GoButton(
    this.label, {
    super.key,
    required this.onTap,
    this.height = 72,
    this.fontSize = 17,
  });

  final String label;
  final VoidCallback? onTap;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Press(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? 0.38 : 1,
          child: Container(
            constraints: BoxConstraints(minHeight: height),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            decoration: BoxDecoration(
              color: oh.go,
              borderRadius: BorderRadius.circular(height / 2),
              boxShadow: oh.light || onTap == null
                  ? const []
                  : [BoxShadow(color: oh.go.withValues(alpha: 0.35), blurRadius: 36)],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OhIcon(NavIcons.go, color: oh.onLit, stroke: 2.25),
                SizedBox(width: fontSize > 18 ? 12 : 10),
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: oh.button.copyWith(fontSize: fontSize, height: 1.2, color: oh.onLit),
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

/// Two or three figures side by side with a word under each, parted by hairlines.
class NavStats extends StatelessWidget {
  const NavStats(
    this.items, {
    super.key,
    this.size = 28,
    this.gap = 28,
    this.alignment = Alignment.center,
  });

  /// The figure and the word under it.
  final List<(String, String)> items;
  final double size;
  final double gap;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    // Scaled down as a whole rather than wrapped: the figures belong on one line.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, (value, label)) in items.indexed) ...[
            if (i > 0)
              Container(
                width: 1,
                height: size + 18,
                margin: EdgeInsets.symmetric(horizontal: gap),
                color: oh.text.withValues(alpha: 0.10),
              ),
            Semantics(
              label: '$label: $value',
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value,
                    style: oh.num(size, weight: 500).copyWith(height: 1.2, letterSpacing: 0),
                  ),
                  const SizedBox(height: 2),
                  Text(label, style: oh.small.copyWith(fontSize: 12, height: 1.3, color: oh.text3)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A place of a list: its name, where it is, and how far in a straight line when that is known.
class PlaceRow extends StatelessWidget {
  const PlaceRow(this.place, {super.key, this.distance, required this.onTap, this.onLongPress});

  final Place place;
  final Quantity? distance;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap == null
            ? null
            : () {
                unawaited(HapticFeedback.selectionClick());
                onTap!();
              },
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(place.name, style: oh.heading.copyWith(letterSpacing: 0)),
                      if (place.detail.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(place.detail, style: oh.small.copyWith(fontSize: 14, height: 1.3)),
                      ],
                    ],
                  ),
                ),
                if (distance != null) ...[
                  const SizedBox(width: 16),
                  Text.rich(
                    TextSpan(
                      text: '${distance!.value} ',
                      children: [
                        TextSpan(
                          text: distance!.unit,
                          style: TextStyle(fontSize: 15, color: oh.text2),
                        ),
                      ],
                    ),
                    style: oh.num(22, weight: 500).copyWith(height: 1.2, letterSpacing: 0),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `4.2 km`, for a line of text.
String distanceText(double metres, {required bool metric}) =>
    formatDistance(metres, metric: metric).toString();

/// Leaves everything between Home and here and shows the riding screen, so that Back from the
/// ride lands on Home. Without a riding screen the ride still runs; Home is all there is to show.
void openRide(BuildContext context) {
  final ride = AppScope.of(context).links['ride'];
  final navigator = Navigator.of(context);
  if (ride == null) {
    navigator.popUntil((route) => route.isFirst);
  } else {
    unawaited(
      navigator.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: ride),
        (route) => route.isFirst,
      ),
    );
  }
}

/// Runs [start], one of the controller's ways to begin a ride, and opens the riding screen once
/// the ride is on.
Future<void> startAndOpenRide(BuildContext context, Future<void> Function() start) async {
  final nav = AppScope.of(context).get<NavController>();
  unawaited(HapticFeedback.mediumImpact());
  await start();
  if (context.mounted && nav.phase == NavPhase.riding) openRide(context);
}
