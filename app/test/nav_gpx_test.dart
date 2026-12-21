import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/nav/data/route_library.dart';
import 'package:openhalo/nav/gpx.dart';
import 'package:sh2_core/sh2_core.dart';

/// 0.004 degrees east (about 310 m), then 0.002 degrees south (about 220 m), climbing 12 m.
const track = '''<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" creator="test" xmlns="http://www.topografix.com/GPX/1/1">
  <metadata><name>File name</name></metadata>
  <wpt lat="46.0" lon="7.0"><name>Fountain</name></wpt>
  <trk>
    <name>Mont-Royal sunrise</name>
    <trkseg>
      <trkpt lat="46.0000" lon="7.0000"><ele>400</ele><time>2026-06-01T06:00:00Z</time></trkpt>
      <trkpt lat="46.0000" lon="7.0020"><ele>404.5</ele></trkpt>
      <trkpt lat="46.0000" lon="7.0040"><ele>408</ele></trkpt>
    </trkseg>
    <trkseg>
      <trkpt lat="45.9990" lon="7.0040"><ele>412</ele></trkpt>
      <trkpt lat="45.9980" lon="7.0040"><ele>406</ele></trkpt>
      <trkpt lat="bad" lon="7.0040"/>
    </trkseg>
  </trk>
</gpx>''';

const routeOnly = '''<gpx version="1.1" creator="planner">
  <rte>
    <name>Rive-Sud</name>
    <rtept lat="46.0" lon="7.0"/>
    <rtept lat="46.0" lon="7.01"/>
  </rte>
</gpx>''';

const prefixed = '''<g:gpx xmlns:g="http://www.topografix.com/GPX/1/1" version="1.1">
  <g:trk><g:trkseg>
    <g:trkpt lat="46.0" lon="7.0"/><g:trkpt lat="46.001" lon="7.0"/>
  </g:trkseg></g:trk>
</g:gpx>''';

void main() {
  group('GPX', () {
    test('a track gives its name, its points across segments and its heights', () {
      final gpx = parseGpx(track);
      expect(gpx.name, 'Mont-Royal sunrise');
      expect(gpx.points.length, 5);
      expect(gpx.points[3].latitude, 45.999);
      expect(gpx.elevations, [400, 404.5, 408, 412, 406]);
      final profile = gpx.profile!;
      expect(profile.samples.last.distance, closeTo(532, 3));
      expect(profile.climb, 12);
      expect(profile.highest.elevation, 412);

      final route = gpx.toRoute();
      expect(route.destination, 'Mont-Royal sunrise');
      expect(route.length, closeTo(532, 3));
      expect(route.points.length, 3, reason: 'points on a straight line are dropped');
      expect(route.maneuvers.single.text, 'Turn right');
      expect(route.maneuvers.single.angle, closeTo(90, 2));
    });

    test('a file with only a route, or with prefixed elements, is read too', () {
      final planned = parseGpx(routeOnly);
      expect(planned.name, 'Rive-Sud');
      expect(planned.points.length, 2);
      expect(planned.profile, isNull);
      final named = parseGpx(prefixed, fallbackName: 'morning');
      expect(named.name, 'morning');
      expect(named.points.length, 2);
    });

    test('files without a line are refused in words', () {
      expect(() => parseGpx('not xml at all <'), throwsA(isA<GpxException>()));
      expect(() => parseGpx('<kml></kml>'), throwsA(isA<GpxException>()));
      expect(
        () => parseGpx('<gpx><wpt lat="46" lon="7"/></gpx>'),
        throwsA(isA<GpxException>().having((e) => e.message, 'message', contains('no track'))),
      );
      final spot = parseGpx(
        '<gpx><trk><trkseg><trkpt lat="46" lon="7"/><trkpt lat="46" lon="7"/></trkseg></trk></gpx>',
      );
      expect(spot.toRoute, throwsA(isA<GpxException>()));
    });

    test('a ride written as GPX reads back', () {
      final text = writeGpx('Evening & back', const [
        GeoPoint(46, 7),
        GeoPoint(46.001, 7.002),
      ], time: DateTime.utc(2026, 12, 17, 18, 4));
      expect(text, contains('<time>2026-12-17T18:04:00.000Z</time>'));
      final back = parseGpx(text);
      expect(back.name, 'Evening & back');
      expect(back.points.last.longitude, 7.002);
    });
  });

  group('route library', () {
    late Directory directory;
    late RouteLibrary library;
    var now = DateTime(2026, 12, 17, 18);

    setUp(() async {
      directory = Directory('${(await Directory.systemTemp.createTemp('routes')).path}/library');
      library = RouteLibrary(directory, clock: () => now = now.add(const Duration(minutes: 1)));
      await library.load();
    });

    tearDown(() => directory.parent.delete(recursive: true));

    test('imports, lists, opens, renames and deletes, and keeps it all across launches', () async {
      expect(library.routes, isEmpty);
      final first = await library.importGpx(track);
      final second = await library.importGpx(routeOnly, fileName: 'export.GPX');
      final third = await library.importGpx(prefixed, fileName: 'morning.gpx');
      expect(library.routes.map((r) => r.name), ['morning', 'Rive-Sud', 'Mont-Royal sunrise']);
      expect(first.distance, closeTo(532, 3));
      expect(first.climb, 12);
      expect(second.climb, isNull);

      await library.rename(first.id, '  Sunrise loop ');
      await library.rename(second.id, '   ');
      await library.delete(third.id);

      final again = RouteLibrary(directory);
      await again.load();
      expect(again.routes.map((r) => r.name), ['Rive-Sud', 'Sunrise loop']);
      final detail = await again.open(first.id);
      expect(detail.info.name, 'Sunrise loop');
      expect(detail.route.destination, 'Sunrise loop');
      expect(detail.route.maneuvers.length, 1);
      expect(detail.line.length, 5);
      expect(detail.profile!.climb, 12);
      expect(directory.listSync().whereType<File>().length, 3, reason: 'two routes and the list');
    });

    test('a bad file is refused and leaves the library as it was', () async {
      await expectLater(library.importGpx('<gpx/>'), throwsA(isA<GpxException>()));
      expect(library.routes, isEmpty);
      await expectLater(library.open('nope'), throwsA(isA<GpxException>()));
    });
  });
}
