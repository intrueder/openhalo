import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/nav/data/card_settings.dart';
import 'package:openhalo/ui/features/cards/views/ring_cards_screen.dart';
import 'package:openhalo/ui/features/cards/widgets/card_preview.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/harness.dart';

void main() {
  setUpAll(loadAppFonts);

  late Harness h;
  late MemoryStore store;
  late CardSettings cards;

  setUp(() {
    h = Harness.paired();
    store = MemoryStore();
    cards = CardSettings(store);
    h.cards = cards;
  });

  Future<void> open(WidgetTester tester, {bool light = false}) async {
    addTearDown(h.dispose);
    await h.show(tester, const RingCardsScreen(), light: light);
  }

  /// Drags the handle of [name] down by [dy].
  Future<void> drag(WidgetTester tester, String name, double dy) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.bySemanticsLabel('Drag to reorder $name')),
    );
    await tester.pump(const Duration(milliseconds: 50));
    for (var moved = 0.0; moved.abs() < dy.abs(); moved += dy / 8) {
      await gesture.moveBy(Offset(0, dy / 8));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await h.settle(tester);
  }

  /// What the picture of the card [name] shows, as a screen reader says it.
  String preview(WidgetTester tester, String name) {
    final label = tester
        .getSemantics(find.byWidgetPredicate((w) => w is CardPreview && w.name == name))
        .label;
    expect(label, startsWith('$name card preview: '));
    return label.substring('$name card preview: '.length);
  }

  for (final light in [false, true]) {
    testWidgets('the Ring cards screen${light ? ', light' : ''}', (tester) async {
      await cards.setEnabled(HaloCard.averageSpeed, false);
      await open(tester, light: light);

      expect(find.text('Ring cards'), findsOneWidget);
      expect(find.text('Swipe on the device to change cards.'), findsOneWidget);
      for (final name in [
        'Clock',
        'Battery',
        'Speed',
        'Distance',
        'Ride time',
        'Average speed',
        'Navigation',
      ]) {
        expect(find.text(name), findsOneWidget);
      }
      expect(preview(tester, 'Clock'), '18:42');
      expect(preview(tester, 'Speed'), '24 KM/H');
      expect(preview(tester, 'Navigation'), '80 M RUE RACHEL');
      await h.shoot(tester, light ? 'cards_main_light' : 'cards_main');
    });
  }

  testWidgets('a switch takes a card off the ring and puts it back', (tester) async {
    await open(tester);
    expect(cards.isEnabled(HaloCard.battery), isTrue);

    await tester.tap(find.bySemanticsLabel('Show Battery'));
    await h.settle(tester);
    expect(cards.isEnabled(HaloCard.battery), isFalse);
    expect(CardSettings(store).isEnabled(HaloCard.battery), isFalse, reason: 'saved');
    expect(cards.isEnabled(HaloCard.clock), isTrue);

    await tester.tap(find.bySemanticsLabel('Show Battery'));
    await h.settle(tester);
    expect(cards.isEnabled(HaloCard.battery), isTrue);

    expect(cards.isEnabled(HaloCard.goal), isFalse);
    await tester.tap(find.bySemanticsLabel('Show Daily goal'));
    await h.settle(tester);
    expect(cards.isEnabled(HaloCard.goal), isTrue);
  });

  testWidgets('dragging a handle reorders the list', (tester) async {
    await open(tester);
    expect(cards.order.take(3), [HaloCard.clock, HaloCard.battery, HaloCard.speed]);

    await drag(tester, 'Clock', 150);
    expect(cards.order.take(3), [HaloCard.battery, HaloCard.speed, HaloCard.clock]);
    expect(CardSettings(store).order.take(3), [
      HaloCard.battery,
      HaloCard.speed,
      HaloCard.clock,
    ], reason: 'saved');
    expect(
      tester.getTopLeft(find.text('Clock')).dy,
      greaterThan(tester.getTopLeft(find.text('Speed')).dy),
    );

    await drag(tester, 'Clock', -150);
    expect(cards.order.take(3), [HaloCard.clock, HaloCard.battery, HaloCard.speed]);
  });

  testWidgets('a card in the air', (tester) async {
    await open(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.bySemanticsLabel('Drag to reorder Speed')),
    );
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, 18));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await h.settle(tester);
    await h.shoot(tester, 'cards_dragging');
    await gesture.up();
    await h.settle(tester);
  });

  testWidgets('the previews follow the units and the clock of the app', (tester) async {
    await h.settings.setMetric(false);
    await h.settings.setIs24h(false);
    await open(tester);

    expect(preview(tester, 'Clock'), '6:42');
    expect(preview(tester, 'Speed'), '15 MPH');
    expect(preview(tester, 'Distance'), '7.7 MI');
    expect(preview(tester, 'Average speed'), '13.4 AVG MPH');
    expect(preview(tester, 'Navigation'), '260 FT RUE RACHEL');
  });

  testWidgets('holds at 200% text on a small phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    tester.view.physicalSize = const Size(640, 1136);
    await h.settle(tester);
    await h.shoot(tester, 'cards_main_large_text');

    await tester.scrollUntilVisible(
      find.text('Daily goal'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Navigation'), findsOneWidget);
  });
}
