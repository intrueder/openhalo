import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sh2_core/sh2_core.dart';

/// The rides recorded on this phone: one JSON file each, under [directory].
class RideStore extends ChangeNotifier {
  RideStore(this.directory);

  /// Holds the rides' files only; created when needed.
  final Directory directory;

  /// Most recent first.
  List<RideSummary> get rides => List.unmodifiable(_rides);
  var _rides = <RideSummary>[];

  File _file(RideSummary ride) =>
      File('${directory.path}/${ride.start.millisecondsSinceEpoch}.json');

  /// Reads all rides. A file that cannot be read is skipped.
  Future<void> load() async {
    final rides = <RideSummary>[];
    if (await directory.exists()) {
      await for (final entry in directory.list()) {
        if (entry is! File || !entry.path.endsWith('.json')) continue;
        try {
          rides.add(
            RideSummary.fromJson(jsonDecode(await entry.readAsString()) as Map<String, dynamic>),
          );
        } on Object {
          continue;
        }
      }
    }
    _rides = rides..sort((a, b) => b.start.compareTo(a.start));
    notifyListeners();
  }

  Future<void> save(RideSummary ride) async {
    _rides = [ride, ..._rides.where((r) => r.start != ride.start)]
      ..sort((a, b) => b.start.compareTo(a.start));
    notifyListeners();
    await directory.create(recursive: true);
    await _file(ride).writeAsString(jsonEncode(ride.toJson()));
  }

  Future<void> delete(RideSummary ride) async {
    _rides = _rides.where((r) => r.start != ride.start).toList();
    notifyListeners();
    final file = _file(ride);
    if (await file.exists()) await file.delete();
  }
}
