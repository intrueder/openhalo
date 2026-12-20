import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/nav/card_settings.dart';
import 'package:openhalo/nav/daily_goal.dart';
import 'package:openhalo/nav/nav_controller.dart';
import 'package:openhalo/nav/recents.dart';
import 'package:openhalo/nav/ring_cards.dart';
import 'package:openhalo/nav/routing.dart';
import 'package:openhalo/settings.dart';
import 'package:sh2_core/sh2_core.dart';

import 'nav_controller_test.dart' show FakeHalo, FakeLocation, FakeRouting, at;

void main() {
  late FakeHalo halo;
  late FakeLocation location;
  late MemoryStore store;
  late AppSettings settings;
  late CardSettings cards;
  late DailyGoal goal;
  late NavController nav;
  late RingCards ring;
  var now = DateTime(2026, 12, 17, 18, 42);

  Future<Uint8List> ask(HaloCard card) async {
    final mark = halo.sent.length;
    halo.incoming.add(Uint8List.fromList([5, card.index]));
    await pumpEventQueue();
    expect(halo.sent.length, mark + 1, reason: 'one answer for ${card.name}');
    return halo.sent.last;
  }

  /// 10 s at 6 m/s eastwards from x = [from].
  Future<void> ride(double from) async {
    for (var i = 0; i <= 10; i++) {
      now = now.add(const Duration(seconds: 1));
      location.fixes.add(GpsFix(at(from + 6.0 * i, 0), speed: 6));
      await pumpEventQueue();
    }
  }

  setUp(() {
    now = DateTime(2026, 12, 17, 18, 42);
    halo = FakeHalo();
    location = FakeLocation();
    store = MemoryStore();
    settings = AppSettings(store);
    cards = CardSettings(store);
    goal = DailyGoal(store, clock: () => now);
    nav = NavController(
      halo: halo,
      routing: FakeRouting(),
      location: location,
      settings: settings,
      recents: Recents(store),
      cards: cards,
      goal: goal,
      clock: () => now,
    );
    ring = RingCards(
      halo: halo,
      settings: settings,
      cards: cards,
      nav: nav,
      goal: goal,
      clock: () => now,
    );
  });

  tearDown(() {
    ring.dispose();
    nav.dispose();
  });

  group('card settings', () {
    test('default to the official cards without calories, and persist', () async {
      expect(cards.mask, 0x02dd);
      expect(cards.isEnabled(HaloCard.clock), isTrue);
      expect(cards.isEnabled(HaloCard.goal), isFalse);
      await cards.setEnabled(HaloCard.goal, true);
      await cards.setEnabled(HaloCard.clock, false);
      await cards.setEnabled(HaloCard.calories, true);
      expect(cards.mask, 0x029f);
      expect(CardSettings(store).mask, 0x029f);
    });

    test('the list order is the rider\'s', () async {
      expect(cards.order.first, HaloCard.clock);
      await cards.move(0, 2);
      expect(cards.order.take(3), [HaloCard.battery, HaloCard.speed, HaloCard.clock]);
      final again = CardSettings(store);
      expect(again.order, cards.order);
      expect(again.order.toSet(), CardSettings.supported.toSet());
    });
  });

  group('answers', () {
    test('clock and battery, with the mask in every frame', () async {
      final clock = await ask(HaloCard.clock);
      expect(clock.sublist(0, 7), [1, 35, 6, 0xdd, 0x02, 0, 0]);
      expect((clock[7], clock[11], clock.last), (18, 42, 1));
      await settings.setIs24h(false);
      expect((await ask(HaloCard.clock)).last, 0);
      expect(await ask(HaloCard.battery), [1, 35, 9, 0xdd, 0x02, 0, 0]);
    });

    test('ride cards show zeros before a ride and the ride\'s numbers during one', () async {
      expect((await ask(HaloCard.distance)).sublist(7), [0, 0, 0, 0]);
      expect((await ask(HaloCard.speed)).sublist(7), [0, 0, 0]);

      await nav.startFreeRide();
      await ride(0);
      // 6 m/s is 21.6 km/h: the gauge is 54 % of 40 km/h.
      expect((await ask(HaloCard.speed)).sublist(7), [54, 22, 0]);
      expect((await ask(HaloCard.distance)).sublist(7), [0, 0, 0, 60]);
      expect((await ask(HaloCard.time)).sublist(7), [0, 11]);
      final average = await ask(HaloCard.averageSpeed);
      expect(average.sublist(7, 11), [0, 0, 0x54, 0x60], reason: '21 600 m/h');
      expect(average.sublist(11, 15), [0, 0, 0x54, 0x60]);

      await settings.setMetric(false);
      expect((await ask(HaloCard.speed)).sublist(7), [54, 13, 1]);
      final feet = await ask(HaloCard.distance);
      expect(feet[7], 0x80);
      expect(feet[10], 197);
    });

    test('the goal card shows today\'s progress', () async {
      await cards.setEnabled(HaloCard.goal, true);
      await pumpEventQueue();
      expect((await ask(HaloCard.goal))[15], 0);
      await goal.setEnabled(true);
      await goal.setMetres(1000);
      await nav.startFreeRide();
      await ride(0);
      await ride(60);
      await ride(120);
      await ride(180);
      final card = await ask(HaloCard.goal);
      expect(card.sublist(0, 5), [1, 35, 1, 0xdf, 0x02]);
      expect(card[15], inInclusiveRange(23, 24));
    });

    test(
      'the navigation card is the header alone without guidance, the next turn with it',
      () async {
        expect(await ask(HaloCard.navigation), [1, 35, 0, 0xdd, 0x02, 0, 0]);
        await cards.setEnabled(HaloCard.battery, false);
        await nav.choose(Place(name: 'Bakery', detail: '', position: at(500, -300)));
        await nav.startRide();
        location.fixes.add(GpsFix(at(100, 0)));
        await pumpEventQueue();
        final card = await ask(HaloCard.navigation);
        expect(card.sublist(0, 7), [1, 35, 0, 0xdd, 0x00, 0, 0]);
        expect(card.sublist(7, 13), [0, 0, 1, 144, 0, 90], reason: '400 m to a right turn');
        expect(String.fromCharCodes(card.sublist(16, card.length - 1)), 'Mill Lane');
      },
    );

    test('cards the app cannot fill, and unknown ones, get no answer', () async {
      final mark = halo.sent.length;
      halo.incoming.add(Uint8List.fromList([5, HaloCard.calories.index]));
      halo.incoming.add(Uint8List.fromList([5, 42]));
      halo.incoming.add(Uint8List.fromList([4, 80, 20, 0]));
      await pumpEventQueue();
      expect(halo.sent.length, mark);
    });

    test('a card is not sent again while its last answer is still in flight', () async {
      halo.gate = Completer<void>();
      for (var i = 0; i < 3; i++) {
        halo.incoming.add(Uint8List.fromList([5, HaloCard.clock.index]));
        await pumpEventQueue();
      }
      halo.incoming.add(Uint8List.fromList([5, HaloCard.battery.index]));
      await pumpEventQueue();
      expect([for (final c in halo.sent) c[2]], [HaloCard.clock.index, HaloCard.battery.index]);
      halo.gate!.complete();
      halo.gate = null;
      await pumpEventQueue();
      await ask(HaloCard.clock);
    });
  });

  group('mask', () {
    test('is sent when it changes and when a device connects', () async {
      await cards.setEnabled(HaloCard.goal, true);
      await pumpEventQueue();
      expect(halo.sent.single, [1, 35, 0, 0xdf, 0x02, 0, 0]);

      halo.setReady(false);
      await cards.setEnabled(HaloCard.clock, false);
      await pumpEventQueue();
      expect(halo.sent.length, 1);
      halo.setReady(true);
      await pumpEventQueue();
      expect(halo.sent.last, [1, 35, 0, 0x9f, 0x02, 0, 0]);
      // Other news from the device does not send it again.
      halo.batteryPercent = 79;
      halo.setReady(true);
      await pumpEventQueue();
      expect(halo.sent.length, 2);
    });
  });
}
