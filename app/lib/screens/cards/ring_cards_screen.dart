import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../app_scope.dart';
import '../../nav/card_settings.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'card_preview.dart';

const _iconDrag = '<path d="M5 9h14M5 15h14"/>';

/// A card's name and what its figure covers, as the list shows them.
(String, String) _words(HaloCard card) => switch (card) {
  HaloCard.clock => ('Clock', 'Time of day'),
  HaloCard.battery => ('Battery', 'Charge left'),
  HaloCard.speed => ('Speed', 'Right now'),
  HaloCard.distance => ('Distance', 'This ride'),
  HaloCard.time => ('Ride time', 'This ride'),
  HaloCard.averageSpeed => ('Average speed', 'This ride'),
  HaloCard.navigation => ('Navigation', 'Next turn'),
  HaloCard.goal => ('Daily goal', 'Today'),
  HaloCard.calories => ('Calories', 'This ride'),
  HaloCard.co2 => ('CO2 saved', 'This ride'),
};

/// The Ring cards screen: which cards the device shows, each with a picture of its display, and
/// the order the rider keeps them in.
class RingCardsScreen extends StatelessWidget {
  const RingCardsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final cards = scope.get<CardSettings>();
    final settings = scope.settings;
    final oh = Oh.of(context);

    void move(int from, int to) {
      unawaited(HapticFeedback.lightImpact());
      unawaited(cards.move(from, to));
    }

    // Not `OhPage(scroll: true)`: that measures its child, which a list that reorders cannot be.
    // The slivers give the same result: the note sits at the bottom until the content needs the room.
    return OhPage(
      padded: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([cards, settings]),
        builder: (context, _) {
          final order = cards.order;
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.screen, 28, Space.screen, 16),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const OhBar(title: 'Ring cards'),
                      const SizedBox(height: 8),
                      Text(
                        'Swipe on the device to change cards.',
                        style: oh.body.copyWith(
                          fontSize: 15,
                          height: 1.5,
                          color: Color.lerp(oh.text, oh.text2, 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverReorderableList(
                itemCount: order.length,
                onReorderStart: (_) => HapticFeedback.selectionClick(),
                onReorderItem: move,
                proxyDecorator: (child, _, _) => _Lifted(child: child),
                itemBuilder: (context, i) {
                  final card = order[i];
                  return _CardRow(
                    key: ValueKey(card),
                    index: i,
                    card: card,
                    sample: CardSample.of(card, metric: settings.metric, is24h: settings.is24h),
                    enabled: cards.isEnabled(card),
                    onChanged: (on) => cards.setEnabled(card, on),
                    onMoveUp: i == 0 ? null : () => move(i, i - 1),
                    onMoveDown: i == order.length - 1 ? null : () => move(i, i + 1),
                  );
                },
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 28)),
            ],
          );
        },
      ),
    );
  }
}

/// The row under the finger while it is dragged: lifted onto the raised colour.
class _Lifted extends StatelessWidget {
  const _Lifted({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    // The dragged copy lives in the overlay, outside the page that gave the text its defaults.
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned(
            left: 8,
            right: 8,
            top: 0,
            bottom: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(color: oh.raised, borderRadius: BorderRadius.circular(20)),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _CardRow extends StatelessWidget {
  const _CardRow({
    super.key,
    required this.index,
    required this.card,
    required this.sample,
    required this.enabled,
    required this.onChanged,
    required this.onMoveUp,
    required this.onMoveDown,
  });

  final int index;
  final HaloCard card;
  final CardSample sample;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  /// Moving without dragging, for a screen reader; null at the end of the list.
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final (name, covers) = _words(card);
    // With large text the name goes above the row: beside the picture it would break letter by letter.
    final roomy = MediaQuery.textScalerOf(context).scale(10) > 13;
    final handle = ReorderableDragStartListener(
      index: index,
      child: Semantics(
        button: true,
        label: 'Drag to reorder $name',
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Move up'): ?onMoveUp,
          const CustomSemanticsAction(label: 'Move down'): ?onMoveDown,
        },
        child: Container(
          width: 48,
          height: 48,
          color: Colors.transparent,
          padding: const EdgeInsets.only(left: 8),
          alignment: Alignment.center,
          child: OhIcon(_iconDrag, size: 22, color: oh.text3),
        ),
      ),
    );
    final picture = CardPreview(name: name, sample: sample);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(name, style: oh.label.copyWith(fontSize: 16, height: 1.3)),
        const SizedBox(height: 1),
        Text(covers, style: oh.small.copyWith(fontSize: 12, height: 1.3)),
      ],
    );
    final toggle = Semantics(
      container: true,
      label: 'Show $name',
      child: OhSwitch(value: enabled, onChanged: onChanged),
    );
    return Padding(
      // The handle reaches 12 into the page margin, for a touch target of 48.
      padding: const EdgeInsets.fromLTRB(12, 0, Space.screen, 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: roomy
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(padding: const EdgeInsets.only(left: 12), child: words),
                  const SizedBox(height: 4),
                  Row(
                    children: [handle, const SizedBox(width: 8), picture, const Spacer(), toggle],
                  ),
                ],
              )
            : Row(
                children: [
                  handle,
                  const SizedBox(width: 8),
                  picture,
                  const SizedBox(width: 12),
                  Expanded(child: words),
                  const SizedBox(width: 12),
                  toggle,
                ],
              ),
      ),
    );
  }
}
