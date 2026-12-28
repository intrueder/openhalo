import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sh2_core/sh2_core.dart';

import '../core/generation.dart';
import '../core/settings.dart';
import 'data/card_settings.dart';
import 'data/daily_goal.dart';
import 'data/location.dart';
import 'data/recents.dart';
import 'data/ride_store.dart';
import 'data/routing_service.dart';
import 'halo_port.dart';
import 'models/place.dart';
import 'models/riding_style.dart';
import 'models/route_option.dart';
import 'nav_phase.dart';
import 'ride_session.dart';

/// Search and routing before a ride, and the ride itself, one at a time.
///
/// This class plans the trip: search, dropped pins, the route options, and the retries while
/// offline. The ride under way is a [RideSession]; the members about it below pass it on.
class NavController extends ChangeNotifier {
  NavController({
    required this.halo,
    required this.routing,
    required this.location,
    required this.settings,
    this.recents,
    this.cards,
    this.rides,
    this.goal,
    this.arrivalHold = const Duration(seconds: 10),
    this.retryEvery = const Duration(seconds: 15),
    this.rerouteCooldown = const Duration(seconds: 30),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _style = RidingStyle.values.asNameMap()[settings.ridingStyle] ?? RidingStyle.city;
    _wasReady = halo.ready;
    halo.changes.addListener(_onHaloChange);
  }

  final HaloPort halo;
  final RoutingService routing;
  final LocationSource location;
  final AppSettings settings;
  final Recents? recents;
  final CardSettings? cards;
  final RideStore? rides;
  final DailyGoal? goal;

  /// How long the device shows the destination after arrival.
  final Duration arrivalHold;

  /// How often an action that failed for lack of network is tried again by itself.
  final Duration retryEvery;

  /// The least time between two new routes during a ride.
  final Duration rerouteCooldown;
  final DateTime Function() _clock;

  NavPhase get phase => _phase;
  NavPhase _phase = NavPhase.idle;

  /// Last failure, in words for the rider.
  String? get error => _error;
  String? _error;

  List<Place> get results => _results;
  List<Place> _results = const [];

  /// The place chosen, searched or pinned; null for a saved route or a free ride.
  Place? get destination => _destination;
  Place? _destination;

  /// The latest position known, from a ride or from [locate].
  GpsFix? get position => _position;
  GpsFix? _position;

  /// Metres from [position] to [destination] in a straight line, when both are known.
  double? get straightLine => _position == null || _destination == null
      ? null
      : Geo.distance(_position!.position, _destination!.position);

  RidingStyle get style => _style;
  late RidingStyle _style;

  /// The ways to [destination] while in [NavPhase.preview]; the first is the service's best.
  List<RouteOption> get options => _options;
  List<RouteOption> _options = const [];

  int get selected => _selected;
  int _selected = 0;

  RouteOption? get option => _selected < _options.length ? _options[_selected] : null;

  /// The cards of the device's carousel right now: the rider's, plus navigation while guiding.
  int get cardMask =>
      (cards?.mask ?? CardSettings.defaultMask) |
      ((_ride?.guiding ?? false) ? HaloCard.navigation.bit : 0);

  // The ride under way, or just ended: these pass on the members of [RideSession] of the same
  // name, which say what they are, with neutral values without a ride.

  RideKind? get kind => _ride?.kind;
  String get title => _ride?.title ?? '';
  bool get toStart => _ride?.toStart ?? false;
  NavRoute? get route => _ride?.route;
  NavRoute? get upcomingRoute => _ride?.upcomingRoute;
  GuidanceUpdate? get latest => _ride?.latest;
  CompassUpdate? get compass => _ride?.compass;
  bool get rerouting => _ride?.rerouting ?? false;
  bool get wrongWay => _ride?.wrongWay ?? false;
  bool get canReverse => _ride?.canReverse ?? false;
  RideMetrics get metrics => _ride?.metrics ?? const RideMetrics();
  List<GeoPoint> get trace => _ride?.trace ?? const [];
  double? get remaining => _ride?.remaining;
  Duration? get remainingTime => _ride?.remainingTime;

  /// Riding, and no position has come yet.
  bool get waitingForGps => _phase == NavPhase.riding && !(_ride?.located ?? false);

  /// The ride that just ended, in [NavPhase.arrived] and [NavPhase.summary].
  RideSummary? get summary => _ride?.summary;

  /// Follows the saved route the other way, after a wrong-way warning or at any time.
  Future<void> reverseRoute() async {
    if (_phase == NavPhase.riding) await _ride?.reverseRoute();
  }

  /// Carries on against the route: no more warning until the rider rides it forward again.
  void ignoreWrongWay() => _ride?.ignoreWrongWay();

  /// The content of the carousel's navigation card; null when nothing guides.
  Uint8List? navigationCard() => _phase == NavPhase.riding ? _ride?.navigationCard() : null;

  RideSession? _ride;
  Timer? _retryTimer;
  Future<void> Function()? _retry;
  bool _attempting = false;
  late bool _wasReady;
  bool _disposed = false;

  /// Advances when the rider moves on, so that the late answer of a search or route is dropped.
  final _work = Generation();

  // Before a ride.

  /// Refreshes [position], for the map and the distances of a list.
  Future<void> locate() async {
    try {
      _position = await location.current();
      notifyListeners();
    } on LocationException {
      // The screens that use it do without.
    }
  }

  Future<void> search(String query) async {
    final text = query.trim();
    if (text.isEmpty || !_choosing) return;
    await _attempt(() async {
      final work = _work.token;
      final places = await routing.search(text, near: (await _here(wait: false))?.position);
      if (!_work.isCurrent(work)) return;
      _results = places;
      _phase = NavPhase.idle;
      if (places.isEmpty) _error = 'No place found for "$text".';
    });
  }

  /// Describes the point the rider pressed on the map and offers it as [destination].
  Future<void> dropPin(GeoPoint point) async {
    if (!_choosing) return;
    _work.advance();
    final work = _work.token;
    _stopRetrying();
    _error = null;
    _destination = Place(name: 'Dropped pin', detail: '', position: point);
    _phase = NavPhase.pinned;
    notifyListeners();
    try {
      final near = await routing.reverse(point);
      if (!_work.isCurrent(work) || near == null) return;
      _destination = Place(name: 'Dropped pin', detail: 'Near ${near.name}', position: point);
      notifyListeners();
    } on RoutingException {
      // Offline, the pin has no address; it leads there all the same.
    }
  }

  /// Works out the ways to [place] and shows them.
  Future<void> choose(Place place) async {
    if (!_choosing) return;
    _destination = place;
    await _attempt(() async {
      final work = _work.token;
      final here = await _here();
      final options = await routing.options(here!.position, place, style: _style);
      if (!_work.isCurrent(work)) return;
      _options = options;
      _selected = 0;
      _phase = NavPhase.preview;
      unawaited(_loadProfiles(work));
    });
  }

  /// Sets the riding style, for this route and the next ones.
  Future<void> setStyle(RidingStyle style) async {
    if (style == _style) return;
    _style = style;
    notifyListeners();
    await settings.setRidingStyle(style.name);
    final place = _destination;
    if (_phase == NavPhase.preview && place != null) await choose(place);
  }

  void selectOption(int index) {
    if (index < 0 || index >= _options.length) return;
    _selected = index;
    notifyListeners();
  }

  /// Tries again what failed for lack of network.
  Future<void> retry() async {
    if (_phase == NavPhase.offline) await _retry?.call();
  }

  /// Leaves the results, the pin, the preview, the offline notice or the summary.
  void clear() {
    if (_phase == NavPhase.riding || _phase == NavPhase.arrived) return;
    _work.advance();
    _stopRetrying();
    _destination = null;
    _options = const [];
    _ride = null;
    _error = null;
    _phase = NavPhase.idle;
    notifyListeners();
  }

  bool get _choosing =>
      const {NavPhase.idle, NavPhase.offline, NavPhase.pinned, NavPhase.preview}.contains(_phase);

  /// The current position. Without [wait], only when it is known already or comes at once.
  Future<GpsFix?> _here({bool wait = true}) async {
    if (!wait && _position != null) return _position;
    try {
      return _position = await location.current();
    } on LocationException {
      if (wait) rethrow;
      return null; // The search still works, only without a preference for nearby places.
    }
  }

  /// Fills in the heights of the options, each as it arrives; the preview does not wait.
  Future<void> _loadProfiles(int work) async {
    await Future.wait([
      for (final option in _options)
        routing.elevation(option.route).then((profile) {
          if (!_work.isCurrent(work) || profile == null) return;
          _options = [for (final o in _options) identical(o, option) ? o.withProfile(profile) : o];
          notifyListeners();
        }),
    ]);
  }

  /// Runs [action], which needs the network. Offline, the phase says so and [action] is tried
  /// again every [retryEvery], quietly, until it gets through or the rider moves on.
  Future<void> _attempt(Future<void> Function() action, {bool quiet = false}) async {
    // A quiet try must not cut short one that is still waiting for its answer.
    if (quiet && _attempting) return;
    _work.advance();
    final work = _work.token;
    _attempting = true;
    if (!quiet) {
      _stopRetrying();
      _phase = NavPhase.working;
      _error = null;
      notifyListeners();
    }
    try {
      await action();
      if (_work.isCurrent(work) && _phase != NavPhase.offline) _stopRetrying();
    } on RoutingException catch (e) {
      if (!_work.isCurrent(work)) return;
      if (e.offline) {
        _phase = NavPhase.offline;
        _retry = () => _attempt(action);
        _retryTimer ??= Timer.periodic(retryEvery, (_) => _attempt(action, quiet: true));
      } else {
        _stopRetrying();
        _error = e.message;
        _phase = NavPhase.idle;
      }
    } on Object catch (e) {
      if (!_work.isCurrent(work)) return;
      _stopRetrying();
      _error = e.toString();
      _phase = NavPhase.idle;
    } finally {
      if (_work.isCurrent(work)) {
        _attempting = false;
        notifyListeners();
      }
    }
  }

  void _stopRetrying() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _retry = null;
  }

  // Starting a ride.

  /// Starts the ride on the selected route of the preview.
  Future<void> startRide() async {
    final option = this.option, place = _destination;
    if (_phase != NavPhase.preview || option == null || place == null) return;
    await recents?.add(place);
    await _begin(
      RideKind.route,
      place.name,
      guidance: _guide(option.route),
      rerouteTo: place,
      planned: option,
    );
  }

  /// Starts a ride straight towards [to], or towards [destination]: no route, no network.
  Future<void> startCompass([Place? to]) async {
    final place = to ?? _destination;
    if (place == null || !_choosing) return;
    _destination = place;
    await recents?.add(place);
    await _begin(RideKind.compass, place.name, compass: _compassTo(place.position, place.name));
  }

  /// Starts a ride with no target: it is measured and recorded, the device shows its cards.
  Future<void> startFreeRide() async {
    if (!_choosing) return;
    _destination = null;
    await _begin(RideKind.free, 'Free ride');
  }

  /// Starts a ride on a saved [route]. With [GpxStart.rideToStart], a route leads to its first
  /// point when the network gives one, a compass pointer otherwise, and [route] takes over
  /// once the rider is on it.
  Future<void> startGpx(NavRoute route, {GpxStart from = GpxStart.rideToStart}) async {
    if (!_choosing) return;
    _destination = null;
    final name = route.destination;
    if (from == GpxStart.fromHere) return _begin(RideKind.gpx, name, guidance: _guide(route));

    final start = Place(name: 'Start of $name', detail: '', position: route.points.first);
    _work.advance();
    final work = _work.token;
    _stopRetrying();
    _phase = NavPhase.working;
    _error = null;
    notifyListeners();
    Guidance? lead;
    try {
      final here = await _here();
      if (route.nearest(here!.position).distance <= RideSession.joinDistance) {
        if (_work.isCurrent(work)) await _begin(RideKind.gpx, name, guidance: _guide(route));
        return;
      }
      lead = _guide(await routing.route(here.position, start, style: _style));
    } on RoutingException {
      lead = null; // No network or no way there: the compass leads to the start.
    } on LocationException {
      lead = null; // No position yet: the compass waits for one.
    }
    if (!_work.isCurrent(work)) return;
    await _begin(
      RideKind.gpx,
      name,
      guidance: lead,
      compass: lead == null ? _compassTo(start.position, start.name) : null,
      then: route,
      rerouteTo: lead == null ? null : start,
    );
  }

  Guidance _guide(NavRoute route) =>
      Guidance(route, metric: settings.metric, cardMask: _guidingMask);

  CompassGuidance _compassTo(GeoPoint target, String title) => CompassGuidance(
    target: target,
    title: title,
    metric: settings.metric,
    cardMask: _guidingMask,
  );

  int get _guidingMask => (cards?.mask ?? CardSettings.defaultMask) | HaloCard.navigation.bit;

  Future<void> _begin(
    RideKind kind,
    String title, {
    Guidance? guidance,
    CompassGuidance? compass,
    NavRoute? then,
    Place? rerouteTo,
    RouteOption? planned,
  }) async {
    _ride?.end();
    _work.advance();
    _stopRetrying();
    final ride = _ride = RideSession(
      kind: kind,
      title: title,
      halo: halo,
      routing: routing,
      location: location,
      settings: settings,
      goal: goal,
      guide: _guide,
      style: () => _style,
      guidance: guidance,
      compass: compass,
      then: then,
      rerouteTo: rerouteTo,
      planned: planned,
      arrivalHold: arrivalHold,
      rerouteCooldown: rerouteCooldown,
      clock: _clock,
      onChanged: notifyListeners,
      onPosition: (fix) => _position = fix,
      onArrived: () => _phase = NavPhase.arrived,
      onEnded: _keep,
      onLocationFailed: (e) {
        _error = e.toString();
        unawaited(stop());
      },
    );
    _error = null;
    _options = const [];
    _phase = NavPhase.riding;
    notifyListeners();
    await ride.start();
  }

  // Ending a ride.

  /// Ends the ride, or leaves the arrival screen: on to the summary, or back to the start when
  /// the ride was too short for one. [NavPhase.arrived] has no [summary] either in that case.
  Future<void> stop() async {
    final ride = _ride;
    if (ride == null || (_phase != NavPhase.riding && _phase != NavPhase.arrived)) return;
    final ended = _phase == NavPhase.riding ? ride.finish() : null;
    ride.end();
    _phase = ride.summary == null ? NavPhase.idle : NavPhase.summary;
    _destination = null;
    notifyListeners();
    await ride.clearDevice(cardMask: cards?.mask ?? CardSettings.defaultMask);
    if (ended != null) await _keep(ended);
  }

  /// Counts [ride] towards the daily goal and saves it.
  Future<void> _keep(RideSummary ride) async {
    try {
      await goal?.addRide(ride);
      await rides?.save(ride);
    } on Object {
      _error = 'The ride could not be saved on this phone.';
      notifyListeners();
    }
  }

  /// A device that connects during a ride gets the intro it missed.
  void _onHaloChange() {
    final ready = halo.ready;
    if (ready && !_wasReady && _phase == NavPhase.riding) _ride?.resendStart();
    _wasReady = ready;
  }

  /// Work that was under way at [dispose] may still finish, but tells nobody.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ride?.end();
    _work.advance();
    _stopRetrying();
    halo.changes.removeListener(_onHaloChange);
    super.dispose();
  }
}
