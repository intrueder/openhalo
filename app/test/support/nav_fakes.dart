// Shared by the widget tests of the navigation screens: a device port, a GPS and a routing
// service that answer at once. The nav_controller_*_test files use them as well.
import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:openhalo/nav/data/location.dart';
import 'package:openhalo/nav/data/routing_service.dart';
import 'package:openhalo/nav/halo_port.dart';
import 'package:openhalo/nav/models/place.dart';
import 'package:openhalo/nav/models/riding_style.dart';
import 'package:openhalo/nav/models/route_option.dart';
import 'package:sh2_core/sh2_core.dart';

/// A point [east] and [north] metres from a fixed origin.
GeoPoint at(double east, double north) {
  const lat0 = 46.0, lon0 = 7.0;
  const metresPerDegree = 6371000 * pi / 180;
  return GeoPoint(
    lat0 + north / metresPerDegree,
    lon0 + east / (metresPerDegree * cos(lat0 * pi / 180)),
  );
}

/// A device that records what it is sent.
class FakeHalo extends ChangeNotifier implements HaloPort {
  final sent = <Uint8List>[];
  final incoming = StreamController<Uint8List>.broadcast();

  /// While set, a send stays in flight until it completes.
  Completer<void>? gate;

  @override
  bool ready = true;

  @override
  int? batteryPercent = 80;

  @override
  Listenable get changes => this;

  @override
  Stream<Uint8List> get events => incoming.stream;

  @override
  Future<void> send(Iterable<Uint8List> commands) async {
    if (!ready) return;
    for (final command in commands) {
      sent.add(command);
      await gate?.future;
    }
  }

  void setReady(bool value) {
    ready = value;
    notifyListeners();
  }

  /// The (service, command) of everything sent from index [from] on.
  List<(int, int)> since(int from) => [for (final c in sent.skip(from)) (c[0], c[1])];
}

class FakeLocation implements LocationSource {
  final fixes = StreamController<GpsFix>.broadcast();
  GpsFix here = GpsFix(at(0, 0));
  bool allowed = true;

  @override
  Future<GpsFix> current() async => allowed ? here : throw LocationException('no permission');

  @override
  Stream<GpsFix> positions() => fixes.stream;

  @override
  Future<GeoPoint?> lastKnown() async => allowed ? here.position : null;
}

class FakeRouting implements RoutingService {
  final requests = <GeoPoint>[];
  final styles = <RidingStyle>[];
  bool offline = false;
  bool refuses = false;
  bool heights = true;

  /// The street of the first option's only turn, and of the alternative's.
  String street = 'Mill Lane';
  String otherStreet = 'Lake Road';

  /// The riding time of the first option.
  Duration time = const Duration(minutes: 4);

  /// While set, a request for routes waits until it completes.
  Completer<void>? hold;

  void _check() {
    if (offline) throw RoutingException('Routing failed: offline', offline: true);
    if (refuses) throw RoutingException('Routing failed: No path could be found');
  }

  @override
  Future<List<Place>> search(String query, {GeoPoint? near}) async {
    _check();
    return query == 'nowhere'
        ? const []
        : [Place(name: 'Bakery', detail: 'Bern', position: at(500, -300))];
  }

  @override
  Future<Place?> reverse(GeoPoint point) async {
    _check();
    return Place(name: 'Mill Lane', detail: 'Bern', position: point);
  }

  /// East to the destination's longitude, then south or north to it; the alternative goes
  /// along the other two sides of the rectangle.
  @override
  Future<List<RouteOption>> options(
    GeoPoint from,
    Place to, {
    RidingStyle style = RidingStyle.city,
    int alternatives = 2,
  }) async {
    _check();
    requests.add(from);
    styles.add(style);
    await hold?.future;
    final corner = GeoPoint(from.latitude, to.position.longitude);
    final other = GeoPoint(to.position.latitude, from.longitude);
    return [
      RouteOption(
        route: NavRoute(
          points: [from, corner, to.position],
          maneuvers: [Maneuver(pointIndex: 1, angle: 90, text: street)],
          destination: to.name,
        ),
        time: time,
      ),
      if (alternatives > 0)
        RouteOption(
          route: NavRoute(
            points: [from, other, to.position],
            maneuvers: [Maneuver(pointIndex: 1, angle: -90, text: otherStreet)],
            destination: to.name,
          ),
          time: const Duration(minutes: 3),
        ),
    ];
  }

  @override
  Future<ElevationProfile?> elevation(NavRoute route) async => heights
      ? ElevationProfile([
          const ElevationSample(0, 400),
          ElevationSample(route.length, route.maneuvers.first.angle > 0 ? 430 : 410),
        ])
      : null;
}

// Sample data for the destination, map and routes screens, around Montréal.

/// The places found for "marché", each at a fixed distance from `at(0, 0)`.
final samplePlaces = [
  Place(
    name: 'Marché Jean-Talon',
    detail: 'Avenue Henri-Julien, Montréal',
    position: at(2000, 3693),
  ),
  Place(name: 'Marché Atwater', detail: 'Avenue Atwater, Montréal', position: at(-4000, -3919)),
  Place(name: 'Marché Maisonneuve', detail: 'Avenue Morgan, Montréal', position: at(7000, 3662)),
  Place(
    name: 'Marché Bonsecours',
    detail: 'Rue Saint-Paul Est, Montréal',
    position: at(2000, -1814),
  ),
];

/// The recent destinations, most recent first.
final sampleRecents = [
  Place(name: 'Marché Jean-Talon', detail: 'Avenue Henri-Julien', position: at(2000, 3693)),
  Place(name: 'Parc La Fontaine', detail: 'Avenue du Parc-La Fontaine', position: at(1500, 995)),
  Place(name: 'Gare Centrale', detail: 'Rue De La Gauchetière Ouest', position: at(-1200, -2858)),
  Place(name: 'Home', detail: 'Rue Saint-Denis', position: at(-390, 520)),
];

/// Answers with sample data: four markets for "marché", and three ways of 4.2, 3.8 and 4.9 km
/// that take 16, 14 and 19 minutes and climb 38, 41 and 22 m. The ways are drawn from the start
/// for their lengths, not to where the place is. A route to the start of a saved route is the
/// plain one of [FakeRouting].
class SampleRouting extends FakeRouting {
  final _climbs = <NavRoute, double>{};

  @override
  Future<List<Place>> search(String query, {GeoPoint? near}) async {
    if (!query.toLowerCase().contains('march')) return super.search(query, near: near);
    await super.search(query, near: near);
    return samplePlaces;
  }

  @override
  Future<Place?> reverse(GeoPoint point) async {
    await super.reverse(point);
    return Place(name: 'Rue Marie-Anne Est', detail: 'Montréal', position: point);
  }

  @override
  Future<List<RouteOption>> options(
    GeoPoint from,
    Place to, {
    RidingStyle style = RidingStyle.city,
    int alternatives = 2,
  }) async {
    if (to.name.startsWith('Start of')) {
      return super.options(from, to, style: style, alternatives: alternatives);
    }
    await super.options(from, to, style: style, alternatives: alternatives);
    GeoPoint off(double east, double north) {
      final origin = at(0, 0), d = at(east, north);
      return GeoPoint(
        from.latitude + d.latitude - origin.latitude,
        from.longitude + d.longitude - origin.longitude,
      );
    }

    RouteOption way(List<GeoPoint> points, int minutes, double climb) {
      final route = NavRoute(
        points: points,
        maneuvers: [
          for (var i = 1; i < points.length - 1; i++)
            Maneuver(
              pointIndex: i,
              angle: i.isOdd ? 90 : -90,
              text: i.isOdd ? street : otherStreet,
            ),
        ],
        destination: to.name,
      );
      _climbs[route] = climb;
      return RouteOption(
        route: route,
        time: Duration(minutes: minutes),
      );
    }

    return [
      way(
        [
          for (var i = 0; i <= 6; i++) ...[
            off(2000 / 6 * i, 2200 / 6 * i),
            if (i < 6) off(2000 / 6 * i, 2200 / 6 * (i + 1)),
          ],
        ],
        16,
        38,
      ),
      if (alternatives > 0)
        way([off(0, 0), off(40, 630), off(125, 1896), off(1060, 2050), off(2000, 2200)], 14, 41),
      if (alternatives > 1)
        way([off(0, 0), off(-350, 0), off(-350, 2200), off(2000, 2200)], 19, 22),
    ];
  }

  @override
  Future<ElevationProfile?> elevation(NavRoute route) async {
    final climb = _climbs[route];
    if (climb == null) return super.elevation(route);
    return heights
        ? ElevationProfile([
            const ElevationSample(0, 30),
            ElevationSample(route.length, 30 + climb),
          ])
        : null;
  }
}

/// A GPX file of [km] kilometres whose line has the given [shape] and whose heights go through
/// [heights], spread evenly along it and joined smoothly.
String sampleGpx(
  String name, {
  required double km,
  required String shape,
  required List<double> heights,
}) {
  const count = 240;
  final line = <(double, double)>[
    for (var i = 0; i <= count; i++)
      switch (shape) {
        // A lumpy loop that closes on itself.
        'loop' => (
          (1 + 0.25 * sin(3 * 2 * pi * i / count)) * cos(2 * pi * i / count) * 1.4,
          (1 + 0.25 * sin(3 * 2 * pi * i / count)) * sin(2 * pi * i / count),
        ),
        // Up and down a hill, drifting east.
        'zigzag' => (
          4.0 * i / count,
          1.6 * (1 - cos(2 * pi * 2 * i / count)) / 2 + 1.2 * i / count,
        ),
        // A long S.
        _ => (
          3.0 * i / count + 0.5 * sin(2 * pi * i / count),
          3 * i / count - sin(2 * pi * i / count),
        ),
      },
  ];
  var length = 0.0;
  for (var i = 1; i < line.length; i++) {
    length += sqrt(pow(line[i].$1 - line[i - 1].$1, 2) + pow(line[i].$2 - line[i - 1].$2, 2));
  }
  final scale = km * 1000 / length;
  double height(double t) {
    final x = t * (heights.length - 1), i = min(x.floor(), heights.length - 2);
    return heights[i] + (heights[i + 1] - heights[i]) * (1 - cos(pi * (x - i))) / 2;
  }

  final points = StringBuffer();
  for (final (i, (east, north)) in line.indexed) {
    final p = at((east - line.first.$1) * scale, (north - line.first.$2) * scale);
    points.write(
      '<trkpt lat="${p.latitude}" lon="${p.longitude}"><ele>${height(i / count).toStringAsFixed(1)}</ele>'
      '</trkpt>',
    );
  }
  return '<?xml version="1.0"?><gpx version="1.1" creator="test"><trk><name>$name</name><trkseg>$points</trkseg>'
      '</trk></gpx>';
}

/// A street grid in the colours of the dim map. Given to the map in
/// place of tiles, which a test cannot fetch: it does not move with the map.
class SampleStreets extends StatelessWidget {
  const SampleStreets({super.key});

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: CustomPaint(painter: _StreetsPainter(Theme.of(context).brightness == Brightness.light)),
  );
}

class _StreetsPainter extends CustomPainter {
  _StreetsPainter(this.light);

  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    Paint fill(int dark, int bright) => Paint()..color = Color(light ? bright : dark);
    Paint stroke(int dark, int bright, double width) => fill(dark, bright)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-18 * pi / 180);
    canvas.translate(-206, -457);
    canvas.drawRect(const Rect.fromLTWH(-500, 610, 1500, 96), fill(0xFF0A1622, 0xFFCFE1F3));
    canvas.drawRect(const Rect.fromLTWH(20, 260, 100, 100), fill(0xFF0C1711, 0xFFD8E9DA));
    canvas.drawRect(const Rect.fromLTWH(270, 410, 150, 150), fill(0xFF0C1711, 0xFFD8E9DA));
    final street = stroke(0xFF18202A, 0xFFFFFFFF, 3);
    for (var x = -380.0; x <= 870; x += 50) {
      canvas.drawLine(Offset(x, -400), Offset(x, 1400), street);
    }
    for (var y = -390.0; y <= 1360; y += 50) {
      canvas.drawLine(Offset(-500, y), Offset(1000, y), street);
    }
    final main = stroke(0xFF222C38, 0xFFFBFCFD, 8);
    canvas.drawLine(const Offset(220, -400), const Offset(220, 1400), main);
    canvas.drawLine(const Offset(-500, 560), const Offset(1000, 560), main);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StreetsPainter old) => old.light != light;
}
