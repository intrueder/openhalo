import 'package:flutter/foundation.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../core/settings.dart';

/// Which cards the device cycles through, and the order the app lists them in.
class CardSettings extends ChangeNotifier {
  CardSettings(this.store) {
    _mask = (int.tryParse(store.read(_maskKey) ?? '') ?? defaultMask) & supportedMask;
    final saved = [
      for (final name in (store.read(_orderKey) ?? '').split(','))
        ...supported.where((c) => c.name == name),
    ];
    _order = [...saved, ...supported.where((c) => !saved.contains(c))];
  }

  final KeyValueStore store;
  static const _maskKey = 'cards.mask';
  static const _orderKey = 'cards.order';

  /// The cards this app can fill. The firmware also has calories and CO2, which need numbers
  /// the app does not have.
  static const supported = [
    HaloCard.clock,
    HaloCard.battery,
    HaloCard.speed,
    HaloCard.distance,
    HaloCard.time,
    HaloCard.averageSpeed,
    HaloCard.navigation,
    HaloCard.goal,
  ];

  static final supportedMask = supported.fold(0, (mask, card) => mask | card.bit);

  /// The official app's cards, less the one for calories.
  static final defaultMask = Sh2Commands.navCarouselMask & supportedMask;

  /// Bit [HaloCard.bit] is set for each card the device shows.
  int get mask => _mask;
  late int _mask;

  /// [supported] in the order the rider chose for the list. The device itself always cycles in
  /// its own order, that of [HaloCard].
  List<HaloCard> get order => List.unmodifiable(_order);
  late List<HaloCard> _order;

  bool isEnabled(HaloCard card) => _mask & card.bit != 0;

  Future<void> setEnabled(HaloCard card, bool enabled) async {
    final mask = (enabled ? _mask | card.bit : _mask & ~card.bit) & supportedMask;
    if (mask == _mask) return;
    _mask = mask;
    notifyListeners();
    await store.write(_maskKey, '$mask');
  }

  /// Moves the card at [from] in [order] to [to], both as indexes before the move.
  Future<void> move(int from, int to) async {
    if (from == to || from < 0 || from >= _order.length) return;
    final card = _order.removeAt(from);
    _order.insert(to.clamp(0, _order.length), card);
    notifyListeners();
    await store.write(_orderKey, _order.map((c) => c.name).join(','));
  }
}
