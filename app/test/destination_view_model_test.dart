import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/nav/data/recents.dart';
import 'package:openhalo/nav/models/place.dart';
import 'package:openhalo/nav/nav_controller.dart';
import 'package:openhalo/nav/nav_phase.dart';
import 'package:openhalo/ui/features/destination/view_models/destination_view_model.dart';

import 'support/nav_fakes.dart';

void main() {
  late FakeRouting routing;
  late Recents recents;
  late NavController nav;
  late DestinationViewModel model;
  const pause = Duration(milliseconds: 20);

  final bakery = Place(name: 'Bakery', detail: 'Bern', position: at(500, -300));
  final park = Place(name: 'Park', detail: 'Bern', position: at(-200, 100));

  setUp(() async {
    final store = MemoryStore();
    routing = FakeRouting();
    recents = Recents(store);
    await recents.add(park);
    nav = NavController(
      halo: FakeHalo(),
      routing: routing,
      location: FakeLocation(),
      settings: AppSettings(store),
      recents: recents,
    );
    model = DestinationViewModel(nav: nav, recents: recents, debounce: pause);
  });

  tearDown(() {
    model.dispose();
    nav.dispose();
  });

  test('starts with the recent places', () {
    expect(model.searched, isFalse);
    expect(model.places, [park]);
    expect(model.heading, 'Recent');
    expect(model.nothingFound, isFalse);
    expect(model.offline, isFalse);
    expect(model.working, isFalse);
  });

  test('searches once typing pauses, and only from three letters', () async {
    var notified = 0;
    model.addListener(() => notified++);
    model.queryChanged('ba');
    await Future<void>.delayed(pause * 3);
    expect(nav.results, isEmpty);
    expect(notified, 1);

    model.queryChanged('bak');
    model.queryChanged('bake');
    await Future<void>.delayed(pause * 3);
    expect(model.searched, isTrue);
    expect(model.places.single.name, 'Bakery');
    expect(model.heading, '1 place');
  });

  test('a submitted search runs at once and cancels the pending one', () async {
    model.queryChanged('nowhere');
    model.search('nowhere');
    await pumpEventQueue();
    expect(model.places, isEmpty);
    expect(model.nothingFound, isTrue);
    expect(nav.error, contains('No place found'));

    model.search('   ');
    await Future<void>.delayed(pause * 3);
    expect(nav.error, contains('No place found'));
  });

  test('search results need text in the field', () async {
    model.search('bakery');
    await pumpEventQueue();
    // Nothing typed: the field is empty, so the list stays on the recent places.
    expect(model.searched, isFalse);
    expect(model.places, [park]);
  });

  test('the heading says when a search or a route is under way', () async {
    model.queryChanged('bakery');
    routing.hold = Completer<void>();
    model.search('bakery');
    expect(model.working, isTrue);
    expect(model.heading, 'Searching');
    await pumpEventQueue();

    unawaited(nav.choose(bakery));
    await pumpEventQueue();
    expect(model.routing, isTrue);
    expect(model.heading, 'Working out the route');
    routing.hold!.complete();
    await pumpEventQueue();
  });

  test('clearing goes back to the recent places', () async {
    model.queryChanged('bakery');
    model.search('bakery');
    await pumpEventQueue();
    expect(model.searched, isTrue);

    var notified = 0;
    model.addListener(() => notified++);
    model.clear();
    expect(notified, greaterThan(0));
    expect(model.searched, isFalse);
    expect(model.places, [park]);
    expect(model.heading, 'Recent');
  });

  test('clearing cancels a search that has not started', () async {
    model.queryChanged('bakery');
    model.clear();
    await Future<void>.delayed(pause * 3);
    expect(nav.results, isEmpty);
  });

  test('forgetting a recent place removes it', () async {
    var notified = 0;
    model.addListener(() => notified++);
    await model.forget(park);
    expect(recents.places, isEmpty);
    expect(model.places, isEmpty);
    expect(notified, greaterThan(0));
  });

  test('offline is reported from the controller', () async {
    routing.offline = true;
    model.queryChanged('bakery');
    model.search('bakery');
    await pumpEventQueue();
    expect(model.offline, isTrue);
  });

  group('preview', () {
    test('opens when routes arrive, once, and again after it closed', () async {
      var shown = 0;
      Completer<void>? open;
      model.showPreview = () {
        shown++;
        return (open = Completer<void>()).future;
      };
      await nav.choose(bakery);
      expect(nav.phase, NavPhase.preview);
      expect(shown, 1);
      expect(model.previewOpen, isTrue);

      // More news while it is open does not open a second one.
      await nav.locate();
      expect(shown, 1);

      open!.complete();
      await pumpEventQueue();
      expect(model.previewOpen, isFalse);
      await nav.locate();
      expect(shown, 2);
    });

    test('waits while the screen cannot show it', () async {
      var asked = 0;
      model.showPreview = () {
        asked++;
        return null;
      };
      await nav.choose(bakery);
      expect(asked, greaterThan(0));
      expect(model.previewOpen, isFalse);
    });
  });

  test('leaving ends the search', () async {
    routing.hold = Completer<void>();
    unawaited(nav.choose(bakery));
    await pumpEventQueue();
    expect(model.working, isTrue);
    model.leave();
    expect(nav.phase, NavPhase.idle);
    expect(nav.destination, isNull);
    routing.hold!.complete();
    await pumpEventQueue();
    expect(nav.phase, NavPhase.idle);
  });
}
