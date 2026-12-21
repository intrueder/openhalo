// A NavController on the fakes of nav_fakes.dart, for the nav_controller_*_test files. The state
// is top-level so that the tests read it as if it were local to their main(); each test file
// runs in its own isolate, so no two files share it.

import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/nav/data/card_settings.dart';
import 'package:openhalo/nav/data/daily_goal.dart';
import 'package:openhalo/nav/data/recents.dart';
import 'package:openhalo/nav/data/ride_store.dart';
import 'package:openhalo/nav/models/place.dart';
import 'package:openhalo/nav/nav_controller.dart';
import 'package:sh2_core/sh2_core.dart';

import 'nav_fakes.dart';

late FakeHalo halo;
late FakeLocation location;
late FakeRouting routing;
late MemoryStore store;
late AppSettings settings;
late Recents recents;
late NavController nav;
late DateTime now;

final bakery = Place(name: 'Bakery', detail: 'Bern', position: at(500, -300));

/// A position reached at 5 m/s from the one before.
Future<void> fix(double east, double north, {double? speed, double? course}) async {
  final to = at(east, north);
  now = now.add(
    Duration(milliseconds: (Geo.distance(location.here.position, to) / 5 * 1000).round() + 1),
  );
  location.here = GpsFix(to, speed: speed, course: course);
  location.fixes.add(location.here);
  await pumpEventQueue();
}

NavController create({
  Duration arrivalHold = const Duration(seconds: 10),
  Duration retryEvery = const Duration(minutes: 5),
  RideStore? rides,
  DailyGoal? goal,
  CardSettings? cards,
}) => NavController(
  halo: halo,
  routing: routing,
  location: location,
  settings: settings,
  recents: recents,
  rides: rides,
  goal: goal,
  cards: cards,
  arrivalHold: arrivalHold,
  retryEvery: retryEvery,
  clock: () => now,
);

Future<void> startTo(Place place) async {
  await nav.choose(place);
  await nav.startRide();
}

/// Builds a fresh controller with [create] before each test and disposes of it after.
void useNavController() {
  setUp(() {
    now = DateTime(2026, 12, 17, 18, 4);
    halo = FakeHalo();
    location = FakeLocation();
    routing = FakeRouting();
    store = MemoryStore();
    settings = AppSettings(store);
    recents = Recents(store);
    nav = create();
  });

  tearDown(() => nav.dispose());
}
