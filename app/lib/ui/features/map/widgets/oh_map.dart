import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../../../app/app_scope.dart';
import '../../../../nav/data/map_tiles.dart';
import '../../../core/theme/tokens.dart';
import 'map_style.dart';

LatLng _latLng(GeoPoint p) => LatLng(p.latitude, p.longitude);

/// The map of the design: dim land, one green line, the rider, a pin. It follows what it is
/// given: a new [line] is brought into view, a first [position] centres the map.
class OhMap extends StatefulWidget {
  const OhMap({
    super.key,
    this.line,
    this.others = const [],
    this.position,
    this.pin,
    this.rotation = 0,
    this.onLongPress,
    this.padding = const EdgeInsets.all(48),
    this.interactive = true,
  });

  /// The route on show, drawn in green with its end marked.
  final List<GeoPoint>? line;

  /// Other ways there, drawn faintly under [line].
  final List<List<GeoPoint>> others;

  /// Where the rider is.
  final GeoPoint? position;

  /// A spot the rider picked.
  final GeoPoint? pin;

  /// Degrees the map is turned clockwise; 0 keeps north at the top.
  final double rotation;
  final ValueChanged<GeoPoint>? onLongPress;

  /// Room that controls and panels take from the edges; [line] is fitted inside what is left.
  final EdgeInsets padding;
  final bool interactive;

  @override
  State<OhMap> createState() => _OhMapState();
}

class _OhMapState extends State<OhMap> {
  final _controller = MapController();
  bool _ready = false;

  static const _zoom = 15.0;

  CameraFit? get _fit {
    final line = widget.line;
    if (line == null) return null;
    return CameraFit.coordinates(
      coordinates: line.map(_latLng).toList(),
      padding: widget.padding,
      maxZoom: 17,
    );
  }

  @override
  void didUpdateWidget(OhMap old) {
    super.didUpdateWidget(old);
    if (!_ready) return;
    if (widget.rotation != old.rotation) _controller.rotate(widget.rotation);
    final fit = _fit;
    if (fit != null && !identical(widget.line, old.line)) {
      _controller.fitCamera(fit);
      // Fitting turns the map back to north.
      if (widget.rotation != 0) _controller.rotate(widget.rotation);
    } else if (fit == null &&
        widget.pin == null &&
        old.position == null &&
        widget.position != null) {
      _controller.move(_latLng(widget.position!), _zoom);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final tiles = context.mapTiles;
    final palette = MapPalette.of(oh);
    final dim = AppScope.of(context).settings.mapLook == MapLook.dim;
    final line = widget.line;
    final centre = widget.pin ?? widget.position ?? line?.first;

    Widget? tileLayer;
    if (tiles.layer != null) {
      tileLayer = Builder(builder: tiles.layer!);
    } else if (tiles.urlTemplate != null) {
      tileLayer = TileLayer(
        urlTemplate: tiles.urlTemplate,
        userAgentPackageName: MapTiles.userAgentPackageName,
        maxNativeZoom: tiles.maxNativeZoom,
      );
      // One filter over the whole layer, not one per tile.
      if (dim) tileLayer = ColorFiltered(colorFilter: palette.tint, child: tileLayer);
    }

    return FlutterMap(
      mapController: _controller,
      options: MapOptions(
        // Without anything to show, the whole world; a first position zooms in.
        initialCenter: centre == null ? const LatLng(30, 0) : _latLng(centre),
        initialZoom: centre == null ? 2 : _zoom,
        initialRotation: widget.rotation,
        initialCameraFit: _fit,
        minZoom: 2,
        maxZoom: 19,
        backgroundColor: palette.land,
        // Plain land where tiles are missing or still loading, without flutter_map's grid.
        backgroundGridOptions: null,
        interactionOptions: InteractionOptions(
          // Two fingers do not turn the map: its direction belongs to the direction button.
          flags: widget.interactive
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.none,
        ),
        onLongPress: widget.onLongPress == null
            ? null
            : (_, point) => widget.onLongPress!(GeoPoint(point.latitude, point.longitude)),
        onMapReady: () => _ready = true,
      ),
      children: [
        ?tileLayer,
        PolylineLayer(
          polylines: [
            for (final other in widget.others)
              Polyline(
                points: other.map(_latLng).toList(),
                strokeWidth: 3,
                color: oh.text3.withValues(alpha: 0.4),
              ),
            if (line != null) ...[
              Polyline(
                points: line.map(_latLng).toList(),
                strokeWidth: 18,
                color: oh.go.withValues(alpha: 0.22),
              ),
              Polyline(points: line.map(_latLng).toList(), strokeWidth: 6, color: oh.go),
            ],
          ],
        ),
        MarkerLayer(
          markers: [
            if (widget.position != null)
              Marker(
                point: _latLng(widget.position!),
                width: 22,
                height: 22,
                child: _Dot(fill: oh.voidColor, edge: oh.text, label: 'You are here'),
              ),
            if (line != null)
              Marker(
                point: _latLng(line.last),
                width: 26,
                height: 26,
                child: _Dot(fill: oh.go, edge: oh.voidColor, label: 'Destination'),
              ),
            if (widget.pin != null)
              Marker(
                point: _latLng(widget.pin!),
                width: 54,
                height: 54,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: oh.text.withValues(alpha: 0.35), width: 2),
                  ),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 24,
                      child: _Dot(fill: oh.text, edge: oh.voidColor, label: 'Dropped pin'),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// A round mark with a ring 4 wide around it.
class _Dot extends StatelessWidget {
  const _Dot({required this.fill, required this.edge, required this.label});

  final Color fill;
  final Color edge;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        border: Border.all(color: edge, width: 4),
      ),
    ),
  );
}
