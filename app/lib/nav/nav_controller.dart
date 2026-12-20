import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sh2_core/sh2_core.dart';

import '../settings.dart';
import 'card_settings.dart';
import 'daily_goal.dart';
import 'halo_port.dart';
import 'location.dart';
import 'recents.dart';
import 'ride_store.dart';
import 'routing.dart';

enum NavPhase {
  /// Nothing chosen: search, recents, the map.
  idle,

  /// Waiting for the network or for a first position.
  working,

  /// The search or the route did not get through. [NavController.retry] tries again, and so
  /// does a timer; with a [NavController.destination], compass mode works meanwhile.
  offline,

  /// A pin was dropped on the map: route there, or compass there.
  pinned,

  /// Routes to the destination are on show.
  preview,
  riding,

  /// At the destination; the ride is over and counted.
  arrived,

  /// The numbers of the ride that just ended.
  summary,
}

/// Where a ride on a saved route begins.
enum GpxStart {
  /// Lead to the first point of the route, then follow it.
  rideToStart,

  /// Follow the route from the nearest point of it.
  fromHere,
}

/// Search, routing, guidance and recording for one ride at a time.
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
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _style = RidingStyle.values.asNameMap()[settings.store.read(_styleKey)] ?? RidingStyle.city;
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
  final DateTime Function() _clock;

  static const _styleKey = 'nav.style';

  /// Within this many metres of a saved route, the ride to its start is over.
  static const _joinDistance = 40.0;

  /// A ride shorter than this many metres is not worth a summary or a place in the list.
  static const _shortestRide = 50.0;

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

  /// What the ride under way, or just ended, is.
  RideKind? get kind => _kind;
  RideKind? _kind;

  /// What the ride is called: the destination, the saved route, "Free ride".
  String get title => _title;
  String _title = '';

  /// On the way to the first point of a saved route, by a route or by compass.
  bool get toStart => _then != null;

  /// The route followed right now; null in compass mode and on a free ride.
  NavRoute? get route => _guidance?.route;

  /// The saved route that takes over at its start, while [toStart].
  NavRoute? get upcomingRoute => _then;

  /// State after the latest position while following a route.
  GuidanceUpdate? get latest => _latest;
  GuidanceUpdate? _latest;

  /// State after the latest position in compass mode.
  CompassUpdate? get compass => _compassUpdate;
  CompassUpdate? _compassUpdate;

  /// Riding, and no position has come yet.
  bool get waitingForGps => _phase == NavPhase.riding && !_located;
  bool _located = false;

  bool get rerouting => _rerouting;
  bool _rerouting = false;

  /// The rider follows the route backwards and has not answered yet.
  bool get wrongWay => _latest?.status == GuidanceStatus.wrongWay;

  /// Whether [reverseRoute] makes sense: on a saved route, which is as good one way as the
  /// other. A route to a destination ridden backwards leads away from it.
  bool get canReverse => _kind == RideKind.gpx && _guidance != null && !toStart;

  /// The numbers of the ride under way; zeros without one.
  RideMetrics get metrics => _recorder?.metrics(_clock()) ?? const RideMetrics();

  /// The line ridden so far.
  List<GeoPoint> get trace => _recorder?.trace ?? const [];

  /// Metres left: along the route, or in a straight line in compass mode. Null on a free ride
  /// and before the first position.
  double? get remaining => _guidance != null ? _latest?.remaining : _compassUpdate?.distance;

  /// A guess at the time left, from the routing service's pace or the rider's own.
  Duration? get remainingTime {
    final metres = remaining;
    if (metres == null) return null;
    final planned = _planned;
    if (planned != null && _guidance != null && !toStart && planned.distance > 0) {
      return planned.time * (metres / planned.distance);
    }
    final average = metrics.averageSpeed;
    return Duration(seconds: (metres / (average > 1.5 ? average : _defaultSpeed)).round());
  }

  /// An easy cycling pace in metres per second, for estimates before the rider has one.
  static const _defaultSpeed = 4.5;

  /// The ride that just ended, in [NavPhase.arrived] and [NavPhase.summary].
  RideSummary? get summary => _summary;
  RideSummary? _summary;

  /// The cards of the device's carousel right now: the rider's, plus navigation while guiding.
  int get cardMask =>
      (cards?.mask ?? CardSettings.defaultMask) |
      (_guidance != null || _compass != null ? HaloCard.navigation.bit : 0);

  Guidance? _guidance;
  CompassGuidance? _compass;
  NavRoute? _then;
  Place? _rerouteTo;
  RouteOption? _planned;
  RideRecorder? _recorder;
  StreamSubscription<GpsFix>? _positions;
  Timer? _arrivalTimer;
  Timer? _retryTimer;
  Future<void> Function()? _retry;
  DateTime _lastReroute = DateTime.fromMillisecondsSinceEpoch(0);
  bool _busy = false;
  bool _attempting = false;
  bool _cleared = true;
  late bool _wasReady;
  int _ride = 0;
  int _work = 0;
  bool _disposed = false;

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
      final work = _work;
      final places = await routing.search(text, near: (await _here(wait: false))?.position);
      if (work != _work) return;
      _results = places;
      _phase = NavPhase.idle;
      if (places.isEmpty) _error = 'No place found for "$text".';
    });
  }

  /// Describes the point the rider pressed on the map and offers it as [destination].
  Future<void> dropPin(GeoPoint point) async {
    if (!_choosing) return;
    final work = ++_work;
    _stopRetrying();
    _error = null;
    _destination = Place(name: 'Dropped pin', detail: '', position: point);
    _phase = NavPhase.pinned;
    notifyListeners();
    try {
      final near = await routing.reverse(point);
      if (work != _work || near == null) return;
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
      final work = _work;
      final here = await _here();
      final options = await routing.options(here!.position, place, style: _style);
      if (work != _work) return;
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
    await settings.store.write(_styleKey, style.name);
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
    _work++;
    _stopRetrying();
    _destination = null;
    _options = const [];
    _summary = null;
    _kind = null;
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
          if (work != _work || profile == null) return;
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
    final work = ++_work;
    _attempting = true;
    if (!quiet) {
      _stopRetrying();
      _phase = NavPhase.working;
      _error = null;
      notifyListeners();
    }
    try {
      await action();
      if (work == _work && _phase != NavPhase.offline) _stopRetrying();
    } on RoutingException catch (e) {
      if (work != _work) return;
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
      if (work != _work) return;
      _stopRetrying();
      _error = e.toString();
      _phase = NavPhase.idle;
    } finally {
      if (work == _work) {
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
    _planned = option;
    await _begin(RideKind.route, place.name, guidance: _guide(option.route), rerouteTo: place);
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
    final work = ++_work;
    _stopRetrying();
    _phase = NavPhase.working;
    _error = null;
    notifyListeners();
    Guidance? lead;
    try {
      final here = await _here();
      if (route.nearest(here!.position).distance <= _joinDistance) {
        if (work == _work) await _begin(RideKind.gpx, name, guidance: _guide(route));
        return;
      }
      lead = _guide(await routing.route(here.position, start, style: _style));
    } on RoutingException {
      lead = null; // No network or no way there: the compass leads to the start.
    } on LocationException {
      lead = null; // No position yet: the compass waits for one.
    }
    if (work != _work) return;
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
  }) async {
    final ride = ++_ride;
    _work++;
    _stopRetrying();
    if (kind != RideKind.route) _planned = null;
    _kind = kind;
    _title = title;
    _guidance = guidance;
    _compass = compass;
    _then = then;
    _rerouteTo = rerouteTo;
    _latest = null;
    _compassUpdate = null;
    _summary = null;
    _located = false;
    _rerouting = false;
    _error = null;
    _options = const [];
    _recorder = RideRecorder(start: _clock());
    _phase = NavPhase.riding;
    notifyListeners();
    await _send(_startCommands);
    if (ride != _ride) return;
    _positions = location.positions().listen(
      _onFix,
      onError: (Object e) {
        _error = e.toString();
        unawaited(stop());
      },
    );
  }

  List<Uint8List> get _startCommands => _guidance?.start() ?? _compass?.start() ?? const [];
  List<Uint8List> get _stopCommands => _guidance?.stop() ?? _compass?.stop() ?? const [];

  Future<void> _send(List<Uint8List> commands) async {
    if (commands.isEmpty) return;
    _cleared = false;
    await halo.send(commands);
  }

  // During a ride.

  Future<void> _onFix(GpsFix fix) async {
    final recorder = _recorder;
    if (_phase != NavPhase.riding || recorder == null) return;
    _position = fix;
    _located = true;
    recorder.add(fix, fix.time ?? _clock());
    goal?.setLive(recorder.metrics(_clock()));
    // While the previous instruction is still on its way to the device, the guidance skips
    // this position: it must not get ahead of what the device shows.
    if (_busy) {
      notifyListeners();
      return;
    }
    _busy = true;
    try {
      final commands = <Uint8List>[];
      final then = _then;
      if (then != null &&
          fix.accuracy <= _joinDistance &&
          then.nearest(fix.position).distance <= _joinDistance) {
        commands.addAll(_stopCommands);
        _guidance = _guide(then);
        _compass = null;
        _compassUpdate = null;
        _then = null;
        _rerouteTo = null;
        commands.addAll(_startCommands);
      }
      var arrived = false, rerouteAdvised = false;
      final guidance = _guidance, compass = _compass;
      if (guidance != null) {
        guidance.metric = settings.metric;
        final update = _latest = guidance.update(fix);
        arrived = update.status == GuidanceStatus.arrived;
        rerouteAdvised = update.rerouteAdvised;
        // The device draws the search for a new route; the pointer would wipe it.
        if (!_rerouting) commands.addAll(update.commands);
      } else if (compass != null) {
        compass.metric = settings.metric;
        final update = _compassUpdate = compass.update(fix);
        arrived = update.arrived;
        commands.addAll(update.commands);
      }
      // The start of a saved route is on the route: reaching it is handled above.
      final ended = arrived && _then == null ? _arrive() : null;
      notifyListeners();
      await _send(commands);
      if (ended != null) await _keep(ended);
      if (rerouteAdvised) unawaited(_reroute(fix));
    } finally {
      _busy = false;
    }
  }

  /// Ends the recording at the destination; returns the ride when it is worth keeping.
  RideSummary? _arrive() {
    final summary = _endRecording();
    _phase = NavPhase.arrived;
    final ride = _ride;
    _arrivalTimer = Timer(arrivalHold, () {
      if (ride == _ride) unawaited(_clearDevice());
    });
    return summary;
  }

  Future<void> _reroute(GpsFix fix) async {
    final place = _rerouteTo;
    final now = _clock();
    if (place == null || _rerouting || now.difference(_lastReroute) < const Duration(seconds: 30)) {
      return;
    }
    _lastReroute = now;
    _rerouting = true;
    notifyListeners();
    final ride = _ride;
    await _send([Sh2Commands.navReroute()]);
    try {
      final route = await routing.route(fix.position, place, style: _style);
      if (ride != _ride || _phase != NavPhase.riding) return;
      final old = _guidance;
      final guidance = _guidance = _guide(route);
      _planned = null;
      await _send([...?old?.stop(), ...guidance.start()]);
    } on RoutingException {
      // Offline or no route from here: the pointer keeps leading back to the old route, once
      // the search animation is cleared.
      if (ride == _ride && _phase == NavPhase.riding) await _send(_stopCommands);
    } finally {
      if (ride == _ride) {
        _rerouting = false;
        notifyListeners();
      }
    }
  }

  /// Follows the saved route the other way, after a wrong-way warning or at any time.
  Future<void> reverseRoute() async {
    final old = _guidance;
    if (!canReverse || old == null || _phase != NavPhase.riding) return;
    final guidance = _guidance = _guide(old.route.reversed());
    _latest = null;
    notifyListeners();
    await _send([...old.stop(), ...guidance.start()]);
  }

  /// Carries on against the route: no more warning until the rider rides it forward again.
  void ignoreWrongWay() {
    _guidance?.ignoreWrongWay();
    final latest = _latest;
    if (latest != null && latest.status == GuidanceStatus.wrongWay) {
      _latest = GuidanceUpdate(
        commands: const [],
        status: GuidanceStatus.onRoute,
        remaining: latest.remaining,
        along: latest.along,
        next: latest.next,
      );
    }
    notifyListeners();
  }

  /// The content of the carousel's navigation card; null when nothing guides.
  Uint8List? navigationCard() => _phase == NavPhase.riding
      ? (_guidance?.navigationCard() ?? _compass?.navigationCard())
      : null;

  // Ending a ride.

  /// Ends the ride, or leaves the arrival screen: on to the summary, or back to the start when
  /// the ride was too short for one. [NavPhase.arrived] has no [summary] either in that case.
  Future<void> stop() async {
    if (_phase != NavPhase.riding && _phase != NavPhase.arrived) return;
    final ended = _phase == NavPhase.riding ? _endRecording() : null;
    _ride++;
    _arrivalTimer?.cancel();
    _phase = _summary == null ? NavPhase.idle : NavPhase.summary;
    _destination = null;
    notifyListeners();
    await _clearDevice();
    if (ended != null) await _keep(ended);
  }

  /// Stops recording and sets [summary]; returns the ride when it is worth keeping.
  RideSummary? _endRecording() {
    unawaited(_positions?.cancel());
    _positions = null;
    final recorder = _recorder;
    _recorder = null;
    _rerouting = false;
    if (recorder == null) return null;
    final summary = recorder.finish(_clock(), title: _title, kind: _kind ?? RideKind.free);
    if (summary.metrics.distance < _shortestRide) {
      goal?.discardLive();
      return _summary = null;
    }
    return _summary = summary;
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

  Future<void> _clearDevice() async {
    final commands = _stopCommands;
    _guidance = null;
    _compass = null;
    _then = null;
    _rerouteTo = null;
    if (_cleared) return;
    _cleared = true;
    await halo.send(commands);
  }

  /// A device that connects during a ride gets the intro it missed.
  void _onHaloChange() {
    final ready = halo.ready;
    if (ready && !_wasReady && _phase == NavPhase.riding) unawaited(_send(_startCommands));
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
    _ride++;
    _work++;
    _stopRetrying();
    _arrivalTimer?.cancel();
    unawaited(_positions?.cancel());
    halo.changes.removeListener(_onHaloChange);
    super.dispose();
  }
}
