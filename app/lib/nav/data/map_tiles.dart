import 'package:flutter/widgets.dart';

import '../../core/settings.dart';

/// Where the map's pictures come from. The app puts one into `AppScope.mapTiles` to choose
/// another source; without one, [MapTiles.osm] is used. Tests pass [MapTiles.blank].
class MapTiles {
  const MapTiles({this.urlTemplate, this.attribution, this.layer, this.maxNativeZoom = 19});

  /// The standard tiles of the OpenStreetMap Foundation. Their usage policy allows apps that
  /// identify themselves, show the attribution, keep to the server's cache headers and do not
  /// download in bulk; the address stays replaceable, as the policy asks.
  const MapTiles.osm()
    : this(
        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        attribution: '© OpenStreetMap contributors',
      );

  /// No tiles at all: the land colour, and whatever is drawn on it.
  const MapTiles.blank() : this();

  /// The `{z}/{x}/{y}` address of raster tiles; null for no tile layer.
  final String? urlTemplate;

  /// The credit the source requires, shown on the map for as long as its tiles are.
  final String? attribution;

  /// A layer to put in place of the tiles, inside the map: a drawing, for tests and previews.
  final WidgetBuilder? layer;
  final int maxNativeZoom;

  /// How the app names itself to the tile server.
  static const userAgentPackageName = 'io.github.intrueder.openhalo';
}

/// How the map is coloured.
enum MapLook {
  /// A dim stage on which the route is the only saturated thing.
  dim,

  /// The tiles as their source draws them.
  standard,
}

/// The rider's choices for the map, kept with the app's settings.
extension MapSettings on AppSettings {
  MapLook get mapLook => MapLook.values.asNameMap()[getString('map.look')] ?? MapLook.dim;
  Future<void> setMapLook(MapLook value) => setString('map.look', value.name);

  /// The map turns with the direction of travel instead of keeping north at the top.
  bool get mapHeadingUp => getBool('map.headingUp');
  Future<void> setMapHeadingUp(bool value) => setBool('map.headingUp', value);
}
