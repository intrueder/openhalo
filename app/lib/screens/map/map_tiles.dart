import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../settings.dart';
import '../../ui/tokens.dart';

/// Where the map's pictures come from. The app puts one into `AppScope.extras` to choose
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

  static MapTiles of(BuildContext context) => AppScope.of(context).maybe<MapTiles>() ?? const MapTiles.osm();
}

/// How the map is coloured.
enum MapLook {
  /// The MapStyle board: a dim stage on which the route is the only saturated thing.
  dim,

  /// The tiles as their source draws them.
  standard,
}

/// The rider's choices for the map, kept with the app's settings.
extension MapSettings on AppSettings {
  MapLook get mapLook => MapLook.values.asNameMap()[getString('map.look')] ?? MapLook.dim;
  set mapLook(MapLook value) => setString('map.look', value.name);

  /// The map turns with the direction of travel instead of keeping north at the top.
  bool get mapHeadingUp => getBool('map.headingUp');
  set mapHeadingUp(bool value) => setBool('map.headingUp', value);
}

/// The five flat tones of the MapStyle board.
class MapPalette {
  const MapPalette._(this.land, this.street, this.mainRoad, this.water, this.park);

  static const dark =
      MapPalette._(Color(0xFF0B0F14), Color(0xFF18202A), Color(0xFF222C38), Color(0xFF0A1622), Color(0xFF0C1711));
  static const bright =
      MapPalette._(Color(0xFFE9EDF1), Color(0xFFFFFFFF), Color(0xFFFBFCFD), Color(0xFFCFE1F3), Color(0xFFD8E9DA));

  static MapPalette of(Oh oh) => oh.light ? bright : dark;

  final Color land;
  final Color street;
  final Color mainRoad;
  final Color water;
  final Color park;

  /// Recolours raster tiles drawn in the usual light map colours towards this palette. It is the
  /// "raster tiles in the same palette" fallback of the Flutter board: an approximation, since
  /// only a vector map can be styled feature by feature.
  ColorFilter get tint => ColorFilter.matrix(identical(this, dark) ? _dimDark : _dimBright);
}

const _lumaR = 0.2126, _lumaG = 0.7152, _lumaB = 0.0722;

/// One row of a colour matrix: `gain · luma + chroma · (channel − luma) + offset`.
List<double> _row(int channel, double gain, double chroma, double offset) => [
      (gain - chroma) * _lumaR + (channel == 0 ? chroma : 0),
      (gain - chroma) * _lumaG + (channel == 1 ? chroma : 0),
      (gain - chroma) * _lumaB + (channel == 2 ? chroma : 0),
      0,
      offset * 255,
    ];

/// Maps the cream land of the standard tiles to the board's land and its white streets to the
/// board's street tone; darker things (water, buildings, lettering) sink below the land.
final _dimDark = <double>[
  ..._row(0, 0.81, 0.6, -0.716),
  ..._row(1, 1.05, 1.2, -0.925),
  ..._row(2, 1.38, 1.6, -1.215),
  0, 0, 0, 1, 0,
];

/// Takes most of the colour out and cools what is left, so that streets stay white on grey land.
final _dimBright = <double>[
  ..._row(0, 0.98, 0.4, -0.015),
  ..._row(1, 0.98, 0.4, 0.0),
  ..._row(2, 0.98, 0.4, 0.02),
  0, 0, 0, 1, 0,
];
