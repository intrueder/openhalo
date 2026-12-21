import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/settings.dart';
import '../models/place.dart';

/// The last destinations, most recent first. They stay on this phone.
class Recents extends ChangeNotifier {
  Recents(this.store) {
    try {
      final json = jsonDecode(store.read(_key) ?? '[]') as List;
      _places = [for (final p in json) Place.fromJson(p as Map<String, dynamic>)];
    } on Object {
      _places = []; // Unreadable after an update: start over rather than fail to open.
    }
  }

  final KeyValueStore store;
  static const _key = 'nav.recents';
  static const limit = 8;

  List<Place> get places => List.unmodifiable(_places);
  late List<Place> _places;

  /// Puts [place] first; an earlier entry for the same place goes.
  Future<void> add(Place place) =>
      _save([place, ..._places.where((p) => !p.sameAs(place))].take(limit).toList());

  Future<void> remove(Place place) => _save(_places.where((p) => !p.sameAs(place)).toList());

  Future<void> clear() => _save([]);

  Future<void> _save(List<Place> places) async {
    _places = places;
    notifyListeners();
    await store.write(_key, jsonEncode([for (final p in places) p.toJson()]));
  }
}
