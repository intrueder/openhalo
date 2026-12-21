// Requests are checked as the decoded JSON the fake server received.
// ignore_for_file: avoid_dynamic_calls

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openhalo/core/version.dart';
import 'package:openhalo/nav/data/photon_client.dart' show parsePhoton;
import 'package:openhalo/nav/data/routing_service.dart';
import 'package:openhalo/nav/data/valhalla_client.dart'
    show decodePolyline, parseValhalla, parseValhallaOptions;
import 'package:openhalo/nav/models/place.dart';
import 'package:openhalo/nav/models/riding_style.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/nav_fakes.dart' show at;

String encodePolyline(List<GeoPoint> points) {
  final out = StringBuffer();
  var lastLat = 0, lastLon = 0;
  void write(int delta) {
    var v = delta < 0 ? ~(delta << 1) : delta << 1;
    while (v >= 0x20) {
      out.writeCharCode((0x20 | (v & 0x1f)) + 63);
      v >>= 5;
    }
    out.writeCharCode(v + 63);
  }

  for (final p in points) {
    final lat = (p.latitude * 1e6).round(), lon = (p.longitude * 1e6).round();
    write(lat - lastLat);
    write(lon - lastLon);
    lastLat = lat;
    lastLon = lon;
  }
  return out.toString();
}

void main() {
  test('polyline decoding matches a known Valhalla-precision string', () {
    final points = [
      const GeoPoint(46.123456, 7.654321),
      const GeoPoint(46.123, 7.655),
      const GeoPoint(-0.5, -1.25),
    ];
    final decoded = decodePolyline(encodePolyline(points));
    expect(decoded.length, 3);
    for (var i = 0; i < 3; i++) {
      expect(decoded[i].latitude, closeTo(points[i].latitude, 1e-6));
      expect(decoded[i].longitude, closeTo(points[i].longitude, 1e-6));
    }
  });

  // East 300 m, right turn, south 200 m (a street name change halfway), then a roundabout
  // left onto an eastbound road.
  final shape = [
    at(0, 0), at(300, 0), // 0..1
    at(300, -100), at(300, -200), // 2..3
    at(305, -210), at(315, -212), at(322, -205), // roundabout 4..6
    at(400, -205), at(500, -205), // 7..8
  ];
  Map<String, dynamic> response() => {
    'trip': {
      'legs': [
        {
          'shape': encodePolyline(shape),
          'maneuvers': [
            {
              'type': 1,
              'begin_shape_index': 0,
              'end_shape_index': 1,
              'street_names': ['First Street'],
            },
            {
              'type': 10,
              'begin_shape_index': 1,
              'end_shape_index': 2,
              'street_names': ['Mill Lane'],
            },
            {
              'type': 8,
              'begin_shape_index': 2,
              'end_shape_index': 3,
              'street_names': ['Mill Road'],
            },
            {'type': 26, 'begin_shape_index': 3, 'end_shape_index': 6, 'roundabout_exit_count': 2},
            {
              'type': 27,
              'begin_shape_index': 6,
              'end_shape_index': 8,
              'street_names': ['East Avenue'],
            },
            {'type': 4, 'begin_shape_index': 8, 'end_shape_index': 8},
          ],
        },
      ],
    },
  };

  test('Valhalla response becomes a route with measured turn angles', () {
    final route = parseValhalla(response(), 'Bakery');
    expect(route.destination, 'Bakery');
    expect(route.points.length, shape.length);
    expect(route.maneuvers.map((m) => m.text), ['Mill Lane', 'Exit 2 · East Avenue']);
    expect(route.maneuvers[0].pointIndex, 1);
    expect(route.maneuvers[0].angle, closeTo(90, 2));
    expect(route.maneuvers[1].pointIndex, 3);
    expect(
      route.maneuvers[1].angle,
      closeTo(-90, 3),
      reason: 'south before the roundabout, east after it',
    );
  });

  test('Photon results become places', () {
    final places = parsePhoton({
      'features': [
        {
          'geometry': {
            'coordinates': [7.44, 46.95],
          },
          'properties': {
            'name': 'Bundeshaus',
            'street': 'Bundesplatz',
            'housenumber': '3',
            'city': 'Bern',
            'country': 'Schweiz',
          },
        },
        {
          'geometry': {
            'coordinates': [7.45, 46.96],
          },
          'properties': {'street': 'Marktgasse', 'city': 'Bern'},
        },
        {
          'geometry': {
            'coordinates': [7.0, 46.0],
          },
          'properties': <String, dynamic>{},
        },
      ],
    });
    expect(places.length, 2);
    expect(places[0].name, 'Bundeshaus');
    expect(places[0].detail, 'Bundesplatz 3, Bern, Schweiz');
    expect(places[0].position.latitude, 46.95);
    expect(places[1].name, 'Marktgasse');
    expect(places[1].detail, 'Bern');
  });

  test('the service sends a bicycle request and reports server refusals in words', () async {
    late Map<String, dynamic> sent;
    var service = RoutingService(
      client: MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(jsonEncode(response()), 200);
      }),
    );
    const place = Place(name: 'Bakery', detail: '', position: GeoPoint(46.1, 7.1));
    final route = await service.route(const GeoPoint(46, 7), place);
    expect(sent['costing'], 'bicycle');
    expect(sent['locations'][1], {'lat': 46.1, 'lon': 7.1});
    expect(route.maneuvers.length, 2);

    service = RoutingService(
      client: MockClient(
        (_) async =>
            http.Response('{"error_code":442,"error":"No path could be found for input"}', 400),
      ),
    );
    await expectLater(
      service.route(const GeoPoint(46, 7), place),
      throwsA(
        isA<RoutingException>().having(
          (e) => e.message,
          'message',
          contains('No path could be found'),
        ),
      ),
    );

    service = RoutingService(
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    await expectLater(
      service.search('x'),
      throwsA(
        isA<RoutingException>()
            .having((e) => e.message, 'message', contains('internet'))
            .having((e) => e.offline, 'offline', isTrue),
      ),
    );
  });

  test('a refusal by the server is not "offline"', () async {
    final service = RoutingService(
      client: MockClient((_) async => http.Response('{"error":"No path"}', 400)),
    );
    await expectLater(
      service.options(
        const GeoPoint(46, 7),
        const Place(name: 'x', detail: '', position: GeoPoint(46.1, 7.1)),
      ),
      throwsA(isA<RoutingException>().having((e) => e.offline, 'offline', isFalse)),
    );
  });

  test('riding styles become bicycle costing options, with alternatives asked for', () async {
    final sent = <Map<String, dynamic>>[];
    final service = RoutingService(
      client: MockClient((request) async {
        sent.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(jsonEncode(response()), 200);
      }),
    );
    const place = Place(name: 'Bakery', detail: '', position: GeoPoint(46.1, 7.1));
    await service.options(const GeoPoint(46, 7), place);
    await service.options(const GeoPoint(46, 7), place, style: RidingStyle.road);
    await service.options(const GeoPoint(46, 7), place, style: RidingStyle.trails, alternatives: 1);
    await service.route(const GeoPoint(46, 7), place);
    Map<String, dynamic> bicycle(int i) =>
        sent[i]['costing_options']['bicycle'] as Map<String, dynamic>;
    expect(bicycle(0), {
      'bicycle_type': 'Hybrid',
      'use_roads': 0.2,
      'use_hills': 0.3,
      'avoid_bad_surfaces': 0.5,
    });
    expect(bicycle(1)['bicycle_type'], 'Road');
    expect(bicycle(1)['use_roads'], greaterThan(bicycle(0)['use_roads'] as num));
    expect(bicycle(2)['bicycle_type'], 'Mountain');
    expect(bicycle(2)['avoid_bad_surfaces'], 0);
    expect([for (final s in sent) s['alternates']], [2, 2, 1, null]);
  });

  test('alternates of a Valhalla response become options with distance and time', () {
    final json = <String, dynamic>{
      'trip': <String, dynamic>{
        ...response()['trip'] as Map<String, dynamic>,
        'summary': {'time': 961.4, 'length': 0.7},
      },
    };
    json['alternates'] = [
      {
        'trip': {
          'summary': {'time': 1100, 'length': 0.9},
          'legs': [
            {
              'shape': encodePolyline([at(0, 0), at(0, -205), at(500, -205)]),
              'maneuvers': [
                {
                  'type': 1,
                  'begin_shape_index': 0,
                  'end_shape_index': 1,
                  'street_names': ['Lake Road'],
                },
                {
                  'type': 15,
                  'begin_shape_index': 1,
                  'end_shape_index': 2,
                  'street_names': ['Quay'],
                },
                {'type': 4, 'begin_shape_index': 2, 'end_shape_index': 2},
              ],
            },
          ],
        },
      },
    ];
    final options = parseValhallaOptions(json, 'Bakery');
    expect(options.length, 2);
    expect(options[0].time, const Duration(seconds: 961));
    expect(options[0].turns, 2);
    expect(options[0].climb, isNull);
    expect(options[1].time, const Duration(seconds: 1100));
    expect(options[1].distance, closeTo(705, 2));
    expect(options[1].route.maneuvers.single.text, 'Quay');
    expect(options[1].route.maneuvers.single.angle, closeTo(-90, 2));
    expect(options[1].route.destination, 'Bakery');
  });

  test('heights come from /height as a profile, and a failure only leaves it out', () async {
    late Uri asked;
    late Map<String, dynamic> sent;
    final route = NavRoute(points: [at(0, 0), at(1000, 0)], maneuvers: const [], destination: 'x');
    var service = RoutingService(
      client: MockClient((request) async {
        asked = request.url;
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        final count = (sent['shape'] as List).length;
        return http.Response(
          jsonEncode({
            'range_height': [
              // One point over a lake has no height.
              for (var i = 0; i < count; i++) [i * 50, i == 3 ? null : 400 + 2 * i],
            ],
          }),
          200,
        );
      }),
    );
    final profile = (await service.elevation(route))!;
    expect(asked.host, 'valhalla1.openstreetmap.de');
    expect(asked.path, '/height');
    expect(sent['range'], isTrue);
    expect((sent['shape'] as List).length, 21);
    expect((sent['shape'] as List).last['lon'], closeTo(at(1000, 0).longitude, 1e-9));
    expect(profile.samples.length, 20);
    expect(profile.samples.last.distance, closeTo(1000, 0.5));
    expect(profile.climb, closeTo(40, 0.01));

    service = RoutingService(
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    expect(await service.elevation(route), isNull);
    service = RoutingService(
      client: MockClient((_) async => http.Response('{"height":[1,2]}', 200)),
    );
    expect(await service.elevation(route), isNull);
  });

  test('a pin is described by the nearest named place', () async {
    late Uri asked;
    var service = RoutingService(
      client: MockClient((request) async {
        asked = request.url;
        return http.Response(
          jsonEncode({
            'features': [
              {
                'geometry': {
                  'coordinates': [7.44, 46.95],
                },
                'properties': {'name': 'Mill Lane', 'city': 'Bern'},
              },
            ],
          }),
          200,
        );
      }),
    );
    final place = await service.reverse(const GeoPoint(46.95, 7.44));
    expect(asked.path, '/reverse');
    expect(asked.queryParameters, {'lat': '46.95', 'lon': '7.44'});
    expect(place!.name, 'Mill Lane');
    service = RoutingService(
      client: MockClient((_) async => http.Response('{"features":[]}', 200)),
    );
    expect(await service.reverse(const GeoPoint(46.95, 7.44)), isNull);
  });

  test('a place survives JSON and knows its double', () {
    const place = Place(name: 'Bakery', detail: 'Bern', position: GeoPoint(46.1, 7.1));
    final copy = Place.fromJson(jsonDecode(jsonEncode(place.toJson())) as Map<String, dynamic>);
    expect(copy.name, 'Bakery');
    expect(copy.detail, 'Bern');
    expect(copy.sameAs(place), isTrue);
    expect(
      copy.sameAs(const Place(name: 'Bakery', detail: 'Bern', position: GeoPoint(46.2, 7.1))),
      isFalse,
    );
  });

  test('requests name the app version; a failed address lookup says so', () async {
    final agents = <String?>[];
    final service = RoutingService(
      client: MockClient((request) async {
        agents.add(request.headers['User-Agent']);
        return http.Response('busy', 503);
      }),
    );
    await expectLater(
      service.reverse(const GeoPoint(46, 7)),
      throwsA(
        isA<RoutingException>().having((e) => e.message, 'message', startsWith('Address lookup')),
      ),
    );
    expect(agents.single, startsWith('OpenHalo/$appVersion '));
  });
}
