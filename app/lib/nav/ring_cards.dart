import 'dart:async';
import 'dart:typed_data';

import 'package:sh2_core/sh2_core.dart';

import '../core/settings.dart';
import 'data/card_settings.dart';
import 'data/daily_goal.dart';
import 'halo_port.dart';
import 'nav_controller.dart';

/// Fills the cards of the device's carousel.
///
/// The device asks for the content of the card it shows about once a second; each answer also
/// carries the set of cards, so the set follows [CardSettings] without further ado. The set is
/// sent on its own when it changes and when a device connects.
class RingCards {
  RingCards({
    required this.halo,
    required this.settings,
    required this.cards,
    required this.nav,
    this.goal,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _wasReady = halo.ready;
    _lastMask = _mask;
    _events = halo.events.listen(_onEvent);
    cards.addListener(_sendMask);
    nav.addListener(_onNavChange);
    halo.changes.addListener(_onHaloChange);
  }

  final HaloPort halo;
  final AppSettings settings;
  final CardSettings cards;
  final NavController nav;
  final DailyGoal? goal;
  final DateTime Function() _clock;

  late final StreamSubscription<Uint8List> _events;
  late bool _wasReady;
  late int _lastMask;

  /// Cards whose answer is still on its way: the device asks again before a slow link is done.
  final _inFlight = <int>{};

  int get _mask => nav.cardMask;

  void _onHaloChange() {
    final ready = halo.ready;
    if (ready && !_wasReady) _sendMask();
    _wasReady = ready;
  }

  void _onNavChange() {
    final mask = _mask;
    if (mask == _lastMask) return;
    _lastMask = mask;
    _sendMask();
  }

  void _sendMask() => unawaited(halo.send([Sh2Commands.cardMask(_mask)]));

  void _onEvent(Uint8List message) {
    final event = DeviceEvent.parse(message);
    if (event is CardRequestEvent) unawaited(_answer(event.card));
  }

  Future<void> _answer(int index) async {
    if (index >= HaloCard.values.length || _inFlight.contains(index)) return;
    final content = _content(HaloCard.values[index]);
    if (content == null) return;
    _inFlight.add(index);
    try {
      await halo.send([content]);
    } finally {
      _inFlight.remove(index);
    }
  }

  /// The frame for [card]; null for a card this app cannot fill.
  Uint8List? _content(HaloCard card) {
    final mask = _mask, metric = settings.metric, m = nav.metrics;
    return switch (card) {
      // Without guidance the frame is the bare header, which shows an empty card.
      HaloCard.navigation => switch (nav.navigationCard()) {
        final content? => navCardWithMask(content, mask),
        null => Sh2Commands.cardMask(mask),
      },
      HaloCard.clock => Sh2Commands.cardClock(mask, _clock(), is24h: settings.is24h),
      HaloCard.battery => Sh2Commands.cardBattery(mask),
      HaloCard.speed => Sh2Commands.cardSpeed(mask, m.speed * 3.6, metric: metric),
      HaloCard.distance => Sh2Commands.cardDistance(mask, m.distance.round(), metric: metric),
      HaloCard.time => Sh2Commands.cardTime(mask, m.elapsed),
      HaloCard.averageSpeed => Sh2Commands.cardAverageSpeed(
        mask,
        averageKmh: m.averageSpeed * 3.6,
        currentKmh: m.speed * 3.6,
        metric: metric,
      ),
      HaloCard.goal => Sh2Commands.cardGoal(mask, goal?.percent ?? 0),
      HaloCard.calories || HaloCard.co2 => null,
    };
  }

  void dispose() {
    unawaited(_events.cancel());
    cards.removeListener(_sendMask);
    nav.removeListener(_onNavChange);
    halo.changes.removeListener(_onHaloChange);
  }
}
