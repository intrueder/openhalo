import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sh2_core/sh2_core.dart';

import '../gpx.dart';

/// A route of the library, as its list shows it.
class SavedRoute {
  const SavedRoute({
    required this.id,
    required this.name,
    required this.distance,
    this.climb,
    required this.added,
  });

  factory SavedRoute.fromJson(Map<String, dynamic> json) => SavedRoute(
    id: json['id'] as String,
    name: json['name'] as String,
    distance: (json['distance'] as num).toDouble(),
    climb: (json['climb'] as num?)?.toDouble(),
    added: DateTime.parse(json['added'] as String),
  );

  final String id;
  final String name;

  /// Metres.
  final double distance;

  /// Metres climbed; null when the file has no heights.
  final double? climb;
  final DateTime added;

  SavedRoute renamed(String name) =>
      SavedRoute(id: id, name: name, distance: distance, climb: climb, added: added);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'distance': distance.round(),
    'climb': climb?.round(),
    'added': added.toIso8601String(),
  };
}

/// A route of the library, opened: what its page shows and what a ride follows.
class RouteDetail {
  const RouteDetail({required this.info, required this.route, required this.line, this.profile});

  final SavedRoute info;

  /// To follow, named after [info].
  final NavRoute route;

  /// The line as the file has it, for the map.
  final List<GeoPoint> line;
  final ElevationProfile? profile;
}

/// The GPX routes kept on this phone: each file as it came, under [directory], and a list of
/// them.
class RouteLibrary extends ChangeNotifier {
  RouteLibrary(this.directory, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  /// Holds the library's own files only; created when needed.
  final Directory directory;
  final DateTime Function() _clock;

  /// Most recently added first.
  List<SavedRoute> get routes => List.unmodifiable(_routes);
  var _routes = <SavedRoute>[];

  File get _index => File('${directory.path}/index.json');
  File _file(String id) => File('${directory.path}/$id.gpx');

  /// Reads the list. A missing or unreadable list is an empty library.
  Future<void> load() async {
    try {
      final json = jsonDecode(await _index.readAsString()) as List;
      _routes = [for (final r in json) SavedRoute.fromJson(r as Map<String, dynamic>)];
    } on Object {
      _routes = [];
    }
    notifyListeners();
  }

  /// Adds the GPX file [text]. [fileName] names a route that the file does not name. Throws a
  /// [GpxException] when there is no route in it.
  Future<SavedRoute> importGpx(String text, {String? fileName}) async {
    final fallback = (fileName ?? 'Route').replaceFirst(
      RegExp(r'\.gpx$', caseSensitive: false),
      '',
    );
    final track = parseGpx(text, fallbackName: fallback);
    final now = _clock();
    var id = now.microsecondsSinceEpoch.toRadixString(36);
    while (_routes.any((r) => r.id == id)) {
      id = '${id}x';
    }
    final saved = SavedRoute(
      id: id,
      name: track.name,
      distance: track.toRoute().length,
      climb: track.profile?.climb,
      added: now,
    );
    await directory.create(recursive: true);
    await _file(id).writeAsString(text);
    _routes = [saved, ..._routes];
    await _saveIndex();
    return saved;
  }

  /// The route [id] with its line and heights.
  Future<RouteDetail> open(String id) async {
    final info = _routes.firstWhere(
      (r) => r.id == id,
      orElse: () => throw GpxException('This route is gone.'),
    );
    final String text;
    try {
      text = await _file(id).readAsString();
    } on FileSystemException {
      throw GpxException('The file of this route is gone.');
    }
    final track = parseGpx(text, fallbackName: info.name);
    final route = track.toRoute();
    return RouteDetail(
      info: info,
      route: NavRoute(points: route.points, maneuvers: route.maneuvers, destination: info.name),
      line: track.points,
      profile: track.profile,
    );
  }

  Future<void> rename(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _routes = [for (final r in _routes) r.id == id ? r.renamed(trimmed) : r];
    await _saveIndex();
  }

  Future<void> delete(String id) async {
    _routes = _routes.where((r) => r.id != id).toList();
    await _saveIndex();
    final file = _file(id);
    if (await file.exists()) await file.delete();
  }

  Future<void> _saveIndex() async {
    notifyListeners();
    await directory.create(recursive: true);
    await _index.writeAsString(jsonEncode([for (final r in _routes) r.toJson()]));
  }
}
