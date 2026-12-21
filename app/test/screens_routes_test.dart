// The list of saved GPX routes and the page of one, on a library in a temporary folder.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/app/routes.dart';
import 'package:openhalo/nav/data/gpx_picker.dart';
import 'package:openhalo/nav/data/route_library.dart';
import 'package:openhalo/nav/nav_controller.dart';
import 'package:openhalo/nav/nav_phase.dart';
import 'package:openhalo/ui/core/design_system.dart';
import 'package:openhalo/ui/features/routes/views/route_detail_screen.dart';
import 'package:openhalo/ui/features/routes/views/routes_screen.dart';
import 'package:sh2_core/sh2_core.dart';

import 'support/harness.dart';
import 'support/nav_fakes.dart';

/// Three sample routes, in the order of the list.
final sampleRouteFiles = [
  sampleGpx('Canal de Lachine loop', km: 28.4, shape: 'loop', heights: [20, 80.6, 20]),
  sampleGpx(
    'Mont-Royal sunrise',
    km: 14.2,
    shape: 'zigzag',
    heights: [21, 60, 105, 150, 200, 233, 215, 185, 150, 110, 70, 40, 23],
  ),
  sampleGpx('Rive-Sud out and back', km: 42.6, shape: 's', heights: [15, 75, 15, 76, 15]),
];

/// A harness with a route library and the navigation objects.
class Rig {
  Rig() {
    final folder = Directory.systemTemp.createTempSync('openhalo_routes');
    addTearDown(() => folder.deleteSync(recursive: true));
    var tick = 0;
    library = RouteLibrary(
      folder,
      clock: () => DateTime(2026, 12, 17, 9).add(Duration(minutes: tick++)),
    );
    // The start of every route is 3.2 km away.
    location.here = GpsFix(at(-3200, 0));
    nav = NavController(halo: halo, routing: routing, location: location, settings: h.settings);
    h.routes = library;
    h.nav = nav;
    h.screens[AppRoute.ride] = (_) => const OhPage(child: Text('Riding screen'));
  }

  final h = Harness.paired();
  final halo = FakeHalo();
  final location = FakeLocation();
  final routing = SampleRouting();
  late final RouteLibrary library;
  late final NavController nav;

  /// What the next tap on "Import a GPX file" picks.
  PickedGpx? picked;
  Future<PickedGpx?> pick() async => picked;

  /// Puts the sample routes into the library, the first of the list last.
  Future<void> fill(WidgetTester tester) async {
    for (final file in sampleRouteFiles.reversed) {
      await h.run(tester, () => library.importGpx(file));
    }
  }

  /// Lets the reading and writing of files finish, then the screen follow. A file is read in
  /// several steps, and each needs real time and then a frame to hand over to the next.
  Future<void> files(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await h.run(tester, () async {});
    }
    await h.settle(tester, const Duration(milliseconds: 300));
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await files(tester);
    await h.settle(tester);
  }

  void dispose() {
    nav.dispose();
    h.dispose();
  }
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('an empty library says what a route is for, and imports one', (tester) async {
    final rig = Rig();
    await rig.h.show(tester, RoutesScreen(pick: rig.pick));
    expect(find.text('No routes yet'), findsOneWidget);
    await rig.h.shoot(tester, 'routes_empty');

    // Nothing picked: nothing happens.
    await rig.tap(tester, find.text('Import a GPX file'));
    expect(rig.library.routes, isEmpty);

    rig.picked = const PickedGpx('holiday.jpg', 'not a route');
    await rig.tap(tester, find.text('Import a GPX file'));
    expect(find.text('This file is not a GPX file.'), findsOneWidget);

    rig.picked = PickedGpx('mont-royal.gpx', sampleRouteFiles[1]);
    await rig.tap(tester, find.text('Import a GPX file'));
    expect(rig.library.routes.single.name, 'Mont-Royal sunrise');
    expect(find.text('Mont-Royal sunrise'), findsOneWidget);
    expect(find.text('This file is not a GPX file.'), findsNothing);
    expect(find.text('SAVED'), findsOneWidget);
    rig.dispose();
  });

  for (final light in [false, true]) {
    testWidgets(
      'the saved routes are listed with length and climb${light ? ', light theme' : ''}',
      (tester) async {
        final rig = Rig();
        await rig.fill(tester);
        await rig.h.show(tester, RoutesScreen(pick: rig.pick), light: light);
        await rig.files(tester);
        expect(find.text('Canal de Lachine loop'), findsOneWidget);
        expect(find.text('14.2 km · 210 m climb'), findsOneWidget);
        expect(find.text('42.6 km · 120 m climb'), findsOneWidget);
        await rig.h.shoot(tester, light ? 'routes_list_light' : 'routes_list');
        rig.dispose();
      },
    );
  }

  for (final light in [false, true]) {
    testWidgets(
      'a route shows its figures and heights, and starts a ride${light ? ', light theme' : ''}',
      (tester) async {
        final rig = Rig();
        await rig.fill(tester);
        await rig.h.show(tester, RoutesScreen(pick: rig.pick), light: light);
        await rig.files(tester);
        await rig.tap(tester, find.text('Mont-Royal sunrise'));
        expect(find.byType(RouteDetailScreen), findsOneWidget);
        expect(find.text('14.2 km'), findsNWidgets(2));
        expect(find.text('210 m'), findsOneWidget);
        expect(find.text('Imported on 17 December 2026'), findsOneWidget);
        expect(find.textContaining('233 m at '), findsOneWidget);
        expect(find.text('The start is 3.2 km away.'), findsOneWidget);
        await rig.h.shoot(tester, light ? 'routes_detail_light' : 'routes_detail');
        if (light) return rig.dispose();

        await rig.tap(tester, find.text('Ride to the start'));
        expect(rig.nav.phase, NavPhase.riding);
        expect(rig.nav.kind, RideKind.gpx);
        expect(rig.nav.toStart, isTrue);
        expect(rig.nav.title, 'Mont-Royal sunrise');
        expect(find.text('Riding screen'), findsOneWidget);
        expect(
          find.byType(RoutesScreen, skipOffstage: false),
          findsOneWidget,
          reason: 'here the list is Home',
        );
        expect(find.byType(RouteDetailScreen, skipOffstage: false), findsNothing);
        rig.dispose();
      },
    );
  }

  testWidgets('a route can be followed from where the rider is, renamed and deleted', (
    tester,
  ) async {
    final rig = Rig();
    await rig.fill(tester);
    final id = rig.library.routes[1].id;
    await rig.h.show(tester, RoutesScreen(pick: rig.pick));
    await rig.files(tester);
    await rig.tap(tester, find.text('Mont-Royal sunrise'));

    await rig.tap(tester, find.bySemanticsLabel('Rename or delete'));
    await tester.enterText(find.byType(TextField), 'Sunrise lap');
    await rig.tap(tester, find.text('Save'));
    expect(rig.library.routes[1].name, 'Sunrise lap');
    expect(find.text('Sunrise lap'), findsOneWidget);

    await rig.tap(tester, find.bySemanticsLabel('Rename or delete'));
    await rig.tap(tester, find.text('Delete this route'));
    expect(rig.library.routes.map((r) => r.id), isNot(contains(id)));
    expect(find.byType(RouteDetailScreen), findsNothing);
    expect(find.text('Sunrise lap'), findsNothing);

    await rig.tap(tester, find.text('Rive-Sud out and back'));
    await rig.tap(tester, find.text('Follow from where I am'));
    expect(rig.nav.kind, RideKind.gpx);
    expect(rig.nav.toStart, isFalse);
    expect(find.text('Riding screen'), findsOneWidget);
    rig.dispose();
  });

  testWidgets('both screens hold at twice the text size on a small phone', (tester) async {
    final rig = Rig();
    await rig.fill(tester);
    final id = rig.library.routes[1].id;
    for (final screen in [RoutesScreen(pick: rig.pick), RouteDetailScreen(id: id)]) {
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
      await rig.files(tester);
      expect(tester.takeException(), isNull, reason: '${screen.runtimeType}');
      await tester.pumpWidget(const SizedBox());
    }
    rig.dispose();
  });
}
