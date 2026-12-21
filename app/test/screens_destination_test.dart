// The destination, route preview, route options and map screens, on fakes that answer with the
// sample places and routes of support/nav_fakes.dart.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/app/routes.dart';
import 'package:openhalo/nav/data/map_tiles.dart';
import 'package:openhalo/nav/data/recents.dart';
import 'package:openhalo/nav/data/route_library.dart';
import 'package:openhalo/nav/models/riding_style.dart';
import 'package:openhalo/nav/nav_controller.dart';
import 'package:openhalo/nav/nav_phase.dart';
import 'package:openhalo/ui/core/design_system.dart';
import 'package:openhalo/ui/features/destination/views/destination_screen.dart';
import 'package:openhalo/ui/features/destination/views/route_options_screen.dart';
import 'package:openhalo/ui/features/destination/views/route_preview_screen.dart';
import 'package:openhalo/ui/features/map/views/map_screen.dart';
import 'package:openhalo/ui/features/map/widgets/oh_map.dart';
import 'package:openhalo/ui/features/routes/views/routes_screen.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/harness.dart';
import 'support/nav_fakes.dart';

/// A harness with the navigation objects the screens read from the scope.
class Rig {
  Rig({bool recent = false, bool ride = true}) {
    recents = Recents(h.settings.store);
    nav = NavController(
      halo: halo,
      routing: routing,
      location: location,
      settings: h.settings,
      recents: recents,
    );
    h.nav = nav;
    h.recents = recents;
    h.mapTiles = MapTiles(layer: (_) => const SampleStreets());
    if (ride) h.screens[AppRoute.ride] = (_) => const OhPage(child: Text('Riding screen'));
    if (recent) {
      for (final place in sampleRecents.reversed) {
        unawaited(recents.add(place));
      }
    }
  }

  final h = Harness.paired();
  final halo = FakeHalo();
  final location = FakeLocation();
  final routing = SampleRouting();
  late final Recents recents;
  late final NavController nav;

  /// Stops the controller's timers before the test checks that none is left.
  void dispose() {
    nav.dispose();
    h.dispose();
  }
}

/// 18:26, so that a ride of 16 minutes arrives at 18:42.
DateTime clock() => DateTime(2026, 12, 17, 18, 26);

void main() {
  setUpAll(loadAppFonts);

  Future<void> search(WidgetTester tester, Rig rig, String words) async {
    await tester.enterText(find.byType(TextField), words);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await rig.h.settle(tester);
  }

  Future<void> tap(WidgetTester tester, Rig rig, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await rig.h.settle(tester);
  }

  /// Shows [screen] at twice the text size on a small phone; an overflow fails the test.
  Future<void> cramped(WidgetTester tester, Rig rig, Widget screen) async {
    await rig.h.show(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
          child: screen,
        ),
      ),
    );
    tester.view.physicalSize = const Size(640, 1136);
    await rig.h.settle(tester);
  }

  testWidgets('with no recent place, the screen says how to begin', (tester) async {
    final rig = Rig();
    await rig.h.show(tester, DestinationScreen(clock: clock));
    expect(find.text('Nowhere yet'), findsOneWidget);
    expect(find.text('Where to?'), findsOneWidget);
    await rig.h.shoot(tester, 'dest_empty');

    await search(tester, rig, 'nowhere');
    expect(find.text('Nothing found'), findsOneWidget);
    expect(find.text('No place found for "nowhere".'), findsOneWidget);
    rig.dispose();
  });

  for (final light in [false, true]) {
    testWidgets('recent places are listed with their distance${light ? ', light theme' : ''}', (
      tester,
    ) async {
      final rig = Rig(recent: true);
      await rig.h.show(tester, DestinationScreen(clock: clock), light: light);
      expect(find.text('RECENT'), findsOneWidget);
      expect(find.text('Parc La Fontaine'), findsOneWidget);
      expect(find.textContaining('1.8'), findsOneWidget);
      expect(find.textContaining('650'), findsOneWidget);
      await rig.h.shoot(tester, light ? 'dest_recents_light' : 'dest_recents');
      if (!light) {
        await tester.longPress(find.text('Home'));
        await rig.h.settle(tester);
        await tap(tester, rig, find.text('Remove from recent places'));
        expect(rig.recents.places.map((p) => p.name), isNot(contains('Home')));

        await tap(tester, rig, find.text('Gare Centrale'));
        expect(rig.nav.phase, NavPhase.preview);
        expect(find.text('Start ride'), findsOneWidget);
        expect(find.text('Rue De La Gauchetière Ouest'), findsOneWidget);
      }
      rig.dispose();
    });
  }

  for (final light in [false, true]) {
    testWidgets(
      'a search lists places; one of them opens its route${light ? ', light theme' : ''}',
      (tester) async {
        final rig = Rig();
        await rig.h.show(tester, DestinationScreen(clock: clock), light: light);
        await search(tester, rig, 'marché');
        expect(find.text('4 PLACES'), findsOneWidget);
        expect(find.text('Marché Atwater'), findsOneWidget);
        expect(find.textContaining('5.6'), findsOneWidget);
        if (!light) await rig.h.shoot(tester, 'dest_results');

        await tap(tester, rig, find.text('Marché Jean-Talon'));
        expect(rig.nav.phase, NavPhase.preview);
        expect(find.text('4.2 km'), findsOneWidget);
        expect(find.text('16 min'), findsOneWidget);
        expect(find.text('18:42'), findsOneWidget);
        expect(find.text('11'), findsOneWidget);
        await rig.h.shoot(tester, light ? 'dest_route_light' : 'dest_route');
        if (light) return rig.dispose();

        // Back keeps the results and drops the preview.
        await tap(tester, rig, find.bySemanticsLabel('Back'));
        expect(rig.nav.phase, NavPhase.idle);
        expect(find.text('4 PLACES'), findsOneWidget);

        await tap(tester, rig, find.text('Marché Jean-Talon'));
        await tap(tester, rig, find.text('Start ride'));
        expect(rig.nav.phase, NavPhase.riding);
        expect(rig.nav.kind, RideKind.route);
        expect(rig.recents.places.first.name, 'Marché Jean-Talon');
        expect(find.text('Riding screen'), findsOneWidget);
        // The ride replaced the preview and the search: Back leads to the first screen.
        expect(find.byType(RoutePreviewScreen, skipOffstage: false), findsNothing);
        rig.dispose();
      },
    );
  }

  testWidgets('offline, the screen explains, retries and offers the compass', (tester) async {
    final rig = Rig(recent: true);
    rig.routing.offline = true;
    await rig.h.show(tester, DestinationScreen(clock: clock));
    await search(tester, rig, 'marché');
    expect(rig.nav.phase, NavPhase.offline);
    expect(find.text('Offline'), findsOneWidget);
    expect(find.textContaining('by compass'), findsNothing);
    await rig.h.shoot(tester, 'dest_offline');

    rig.routing.offline = false;
    await tap(tester, rig, find.text('Try again'));
    expect(find.text('4 PLACES'), findsOneWidget);

    // A route that fails offline leaves the place chosen: the compass can lead there.
    rig.routing.offline = true;
    await tap(tester, rig, find.text('Marché Bonsecours'));
    expect(rig.nav.phase, NavPhase.offline);
    await tap(tester, rig, find.text('Ride to Marché Bonsecours by compass'));
    expect(rig.nav.kind, RideKind.compass);
    expect(find.text('Riding screen'), findsOneWidget);
    rig.dispose();
  });

  testWidgets('a route that gets through by itself opens the preview', (tester) async {
    final rig = Rig(recent: true);
    await rig.h.show(tester, DestinationScreen(clock: clock));
    rig.routing.offline = true;
    await tap(tester, rig, find.text('Parc La Fontaine'));
    expect(find.text('Offline'), findsOneWidget);
    rig.routing.offline = false;
    unawaited(rig.nav.retry());
    await rig.h.settle(tester);
    expect(find.byType(RoutePreviewScreen), findsOneWidget);
    rig.dispose();
  });

  testWidgets('a free ride starts without a destination', (tester) async {
    final rig = Rig(ride: false);
    await rig.h.show(tester, DestinationScreen(clock: clock));
    expect(find.text('Routes'), findsNothing, reason: 'no route library in this scope');
    await tap(tester, rig, find.text('Free ride'));
    expect(rig.nav.phase, NavPhase.riding);
    expect(rig.nav.kind, RideKind.free);
    rig.dispose();
  });

  testWidgets('the saved routes are one tap away when the app has a library', (tester) async {
    final rig = Rig();
    rig.h.routes = RouteLibrary(Directory.systemTemp);
    rig.h.screens[AppRoute.routes] = (_) => const RoutesScreen();
    await rig.h.show(tester, DestinationScreen(clock: clock));
    await tap(tester, rig, find.text('Routes'));
    expect(find.text('Import a GPX file'), findsOneWidget);
    rig.dispose();
  });

  testWidgets('the options show three ways and follow the riding style', (tester) async {
    final rig = Rig();
    await tester.runAsync(() => rig.nav.choose(samplePlaces.first));
    await rig.h.show(tester, RoutePreviewScreen(clock: clock));
    await tap(tester, rig, find.text('3 routes'));
    expect(find.text('THREE WAYS THERE'), findsOneWidget);
    for (final word in [
      'Quietest',
      'Fastest',
      'Flattest',
      'Shortest · 3 turns',
      '38',
      '41',
      '22',
    ]) {
      expect(find.text(word), findsOneWidget, reason: word);
    }
    await rig.h.shoot(tester, 'dest_route_options');

    await tap(tester, rig, find.text('Fastest'));
    expect(rig.nav.selected, 1);
    await tap(tester, rig, find.text('Road'));
    expect(rig.routing.styles.last, RidingStyle.road);
    expect(rig.nav.selected, 0);
    expect(find.text('Most direct'), findsOneWidget);

    // Offline while the style changes: the screen says so, and Back leaves the preview too.
    rig.routing.offline = true;
    await tap(tester, rig, find.text('Trails'));
    expect(find.text('NO CONNECTION'), findsOneWidget);
    expect(find.text('Start ride'), findsNothing);
    await tap(tester, rig, find.bySemanticsLabel('Back'));
    expect(find.byType(RoutePreviewScreen), findsNothing);
    rig.dispose();
  });

  for (final light in [false, true]) {
    testWidgets('the map shows the route and starts the ride${light ? ', light theme' : ''}', (
      tester,
    ) async {
      final rig = Rig();
      await tester.runAsync(() => rig.nav.choose(samplePlaces.first));
      await rig.h.show(tester, RoutePreviewScreen(clock: clock), light: light);
      await tap(tester, rig, find.text('Map'));
      expect(find.text('Marché Jean-Talon'), findsOneWidget);
      expect(find.text('38 m'), findsOneWidget);
      expect(tester.widget<OhMap>(find.byType(OhMap)).line, rig.nav.option!.route.points);
      await rig.h.shoot(tester, light ? 'map_route_light' : 'map_route');
      if (light) return rig.dispose();

      await tap(tester, rig, find.text('North up'));
      expect(rig.h.settings.mapHeadingUp, isTrue);
      expect(find.text('Heading up'), findsOneWidget);

      await tap(tester, rig, find.bySemanticsLabel('Map style'));
      await tap(tester, rig, find.text('Standard'));
      expect(rig.h.settings.mapLook, MapLook.standard);
      await tester.tapAt(const Offset(200, 100));
      await rig.h.settle(tester);

      // Back from the map, the preview is still there.
      await tap(tester, rig, find.bySemanticsLabel('Back'));
      expect(rig.nav.phase, NavPhase.preview);
      expect(find.text('By bike'.toUpperCase()), findsOneWidget);

      await tap(tester, rig, find.text('Map'));
      await tap(tester, rig, find.text('Start ride'));
      expect(rig.nav.phase, NavPhase.riding);
      expect(find.text('Riding screen'), findsOneWidget);
      rig.dispose();
    });
  }

  testWidgets('a long press drops a pin to route or to compass to', (tester) async {
    final rig = Rig();
    await rig.h.show(tester, DestinationScreen(clock: clock));
    await tap(tester, rig, find.text('Map'));
    expect(find.text('Hold on the map to drop a pin.'), findsOneWidget);

    await tester.longPressAt(const Offset(250, 330));
    await rig.h.settle(tester);
    expect(rig.nav.phase, NavPhase.pinned);
    expect(find.text('Dropped pin'), findsOneWidget);
    expect(find.textContaining('Near Rue Marie-Anne Est · '), findsOneWidget);
    expect(find.textContaining('in a straight line'), findsOneWidget);
    await rig.h.shoot(tester, 'map_pin');

    await tap(tester, rig, find.text('Route here'));
    expect(rig.nav.phase, NavPhase.preview);
    expect(find.text('3 routes'), findsOneWidget);
    expect(
      find.byType(RoutePreviewScreen, skipOffstage: false),
      findsNothing,
      reason: 'the map shows this preview',
    );

    // Back from the map drops the pin and its routes.
    await tap(tester, rig, find.bySemanticsLabel('Back'));
    expect(rig.nav.phase, NavPhase.idle);
    expect(find.byType(DestinationScreen), findsOneWidget);

    await tap(tester, rig, find.text('Map'));
    await tester.longPressAt(const Offset(120, 400));
    await rig.h.settle(tester);
    await tap(tester, rig, find.text('Compass here'));
    expect(rig.nav.kind, RideKind.compass);
    expect(find.text('Riding screen'), findsOneWidget);
    rig.dispose();
  });

  testWidgets('the map credits its source', (tester) async {
    final rig = Rig();
    rig.h.mapTiles = MapTiles(
      attribution: const MapTiles.osm().attribution,
      layer: (_) => const SampleStreets(),
    );
    await rig.h.show(tester, const MapScreen());
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(const MapTiles.osm().urlTemplate, startsWith('https://tile.openstreetmap.org/'));
    rig.dispose();
  });

  testWidgets('every screen holds at twice the text size on a small phone', (tester) async {
    for (final build in <Widget Function()>[
      () => DestinationScreen(clock: clock),
      () => RoutePreviewScreen(clock: clock),
      () => const RouteOptionsScreen(),
      () => const MapScreen(),
    ]) {
      final rig = Rig(recent: true);
      final screen = build();
      if (screen is! DestinationScreen) {
        await tester.runAsync(() => rig.nav.choose(samplePlaces.first));
      }
      await cramped(tester, rig, screen);
      expect(tester.takeException(), isNull, reason: '${screen.runtimeType}');
      if (screen is DestinationScreen) {
        rig.routing.offline = true;
        await search(tester, rig, 'marché');
        expect(tester.takeException(), isNull, reason: 'offline');
      }
      await tester.pumpWidget(const SizedBox());
      rig.dispose();
    }
  });
}
