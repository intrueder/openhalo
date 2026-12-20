import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../alerts/alerts_controller.dart';
import '../../alerts/rain.dart';
import '../../app_scope.dart';
import '../../halo_controller.dart';
import '../../nav/format.dart';
import '../../nav/nav_controller.dart';
import '../../nav/ride_cues.dart';
import '../../settings.dart';
import '../../ui/halo.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../home/home_parts.dart';
import '../settings/settings_screen.dart' show turnVibrationKey;
import 'ride_parts.dart';
import 'ride_summary_screen.dart';

/// The ride under way, whatever state it is in, then its summary. Leaving ends the ride and
/// goes back to Home.
class RideScreen extends StatefulWidget {
  const RideScreen({super.key, this.share = shareRide});

  /// Hands the summary to another app; replaced in tests.
  final RideSharer share;

  @override
  State<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends State<RideScreen> {
  late NavController _nav;
  late HaloController _halo;
  late AppSettings _settings;
  AlertsController? _alerts;
  Listenable? _all;

  /// A ride was on this screen: when the controller has none any more, the screen is done.
  bool _rode = false;
  bool _left = false;
  RideMode? _mode;

  final _cues = RideCues();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.of(context);
    _nav = scope.get<NavController>();
    _halo = scope.halo;
    _settings = scope.settings;
    _alerts = scope.maybe<AlertsController>();
    final all = Listenable.merge([_nav, _halo, _settings, _alerts, _cues]);
    _all?.removeListener(_onChange);
    _all = all..addListener(_onChange);
    _follow();
  }

  @override
  void dispose() {
    _all?.removeListener(_onChange);
    _cues.dispose();
    super.dispose();
  }

  bool get _riding => _nav.phase == NavPhase.riding || _nav.phase == NavPhase.arrived;

  void _onChange() {
    _follow();
    if (mounted) setState(() {});
  }

  /// Takes in the state of the ride: whether to leave, and what the rider should feel.
  void _follow() {
    final phase = _nav.phase;
    if (_riding || phase == NavPhase.summary) {
      _rode = true;
    } else if (_rode) {
      // Ended with nothing to sum up, or the summary was closed.
      WidgetsBinding.instance.addPostFrameCallback((_) => _leave());
    }
    _mode = _riding ? rideModeOf(_nav) : null;
    _cues.follow(
      _nav,
      _mode,
      rain: _nav.phase == NavPhase.riding && _alerts?.rain != null,
      turnVibration: _settings.getBool(turnVibrationKey, fallback: true),
    );
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  /// Ends the ride. The summary follows, or Home when the ride was too short for one.
  void _end() {
    if (_riding) {
      unawaited(_nav.stop());
    } else {
      _leave();
    }
  }

  void _closeSummary() {
    _nav.clear();
    _leave();
  }

  @override
  Widget build(BuildContext context) {
    final summary = _nav.summary;
    final showSummary = _nav.phase == NavPhase.summary && summary != null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) showSummary ? _closeSummary() : _end();
      },
      child: showSummary
          ? RideSummaryScreen(
              ride: summary,
              onDone: _closeSummary,
              share: widget.share,
              notice: _nav.error,
              reveal: true,
            )
          : _RideView(
              nav: _nav,
              mode: _mode,
              metric: _settings.metric,
              haloReady: _halo.phase == HaloPhase.ready,
              haloLost:
                  _halo.phase == HaloPhase.disconnected || _halo.phase == HaloPhase.connecting,
              rain: _nav.phase == NavPhase.riding ? _alerts?.rain : null,
              rainOnRing: _cues.rainOnRing,
              onEnd: _end,
            ),
    );
  }
}

/// What one riding state puts on the screen.
class _Guide {
  const _Guide({
    required this.scene,
    required this.icon,
    required this.iconLabel,
    required this.hue,
    this.turn = 0,
    required this.label,
    required this.value,
    this.unit,
    this.size = 168,
    this.line = '',
  });

  final HaloScene scene;
  final String icon;
  final String iconLabel;
  final HaloHue hue;

  /// Degrees the shape is turned by, for the pointer back to the route.
  final double turn;
  final String label;
  final String value;
  final String? unit;
  final double size;
  final String line;
}

class _RideView extends StatelessWidget {
  const _RideView({
    required this.nav,
    required this.mode,
    required this.metric,
    required this.haloReady,
    required this.haloLost,
    required this.rain,
    required this.rainOnRing,
    required this.onEnd,
  });

  final NavController nav;

  /// Null while the ride has not started yet.
  final RideMode? mode;
  final bool metric;
  final bool haloReady;
  final bool haloLost;
  final RainOutlook? rain;
  final bool rainOnRing;
  final VoidCallback onEnd;

  static const _searchingStray = HaloScene(HaloKind.searching, hue: HaloHue.stray);

  /// The ring mirrors the device: dark without it, and blue for a moment when rain is new.
  HaloScene _ring(HaloScene scene) {
    if (!haloReady) return const HaloScene.off();
    return rainOnRing ? const HaloScene.rain() : scene;
  }

  Quantity _distance(double metres) => formatDistance(metres, metric: metric);

  _Guide _guide() {
    final latest = nav.latest;
    switch (mode) {
      case null:
        return const _Guide(
          scene: HaloScene.searching(),
          icon: RideIcons.reroute,
          iconLabel: 'Starting',
          hue: HaloHue.beam,
          label: 'One moment',
          value: 'Starting',
          size: 76,
        );
      case RideMode.gps || RideMode.compass || RideMode.free:
        return const _Guide(
          scene: HaloScene.searching(),
          icon: RideIcons.gps,
          iconLabel: 'Waiting for GPS',
          hue: HaloHue.beam,
          label: 'Waiting for GPS',
          value: 'Finding you',
          size: 76,
          line: 'Stay in the open for a moment',
        );
      case RideMode.rerouting:
        return const _Guide(
          scene: HaloScene.searching(),
          icon: RideIcons.reroute,
          iconLabel: 'Finding a new route',
          hue: HaloHue.beam,
          label: 'Keep riding',
          value: 'New route',
          size: 76,
          line: 'Ready in a few seconds',
        );
      case RideMode.wrongWay:
        return const _Guide(
          scene: HaloScene.wrongWay(),
          icon: OhIcons.turnAround,
          iconLabel: 'Turn around',
          hue: HaloHue.stray,
          label: 'You are following the route backwards',
          value: 'Turn around',
          size: 72,
        );
      case RideMode.arrived:
        return _Guide(
          scene: const HaloScene.arrived(),
          icon: RideIcons.arrived,
          iconLabel: 'Arrived',
          hue: HaloHue.go,
          label: 'You have arrived at',
          value: 'Arrived',
          size: 96,
          line: nav.title,
        );
      case RideMode.offRoute:
        final away = _distance(latest!.offRouteDistance);
        final angle = latest.pointerAngle;
        // Until the rider has moved, nobody knows which way they face.
        if (angle == null) {
          return _Guide(
            scene: _searchingStray,
            icon: RideIcons.gps,
            iconLabel: 'Off route',
            hue: HaloHue.stray,
            label: 'Off route. The route is',
            value: away.value,
            unit: away.unit,
            line: 'away. Ride on to see which way',
          );
        }
        final clockwise = (angle % 360).toDouble();
        return _Guide(
          scene: HaloScene.offRoute(clockwise),
          icon: OhIcons.turnStraight,
          iconLabel: 'The route is at $angle degrees',
          hue: HaloHue.stray,
          turn: clockwise,
          label: 'Off route. Head this way for',
          value: away.value,
          unit: away.unit,
          line: 'back to the route',
        );
      case RideMode.approach:
        final next = latest!.next!;
        final shape = turnShape(next.angle);
        final metres = distanceAhead(nav);
        final ahead = _distance(metres);
        return _Guide(
          scene: HaloScene.turn(angle: shape.ring, distance: metres),
          icon: shape.icon,
          iconLabel: shape.phrase,
          hue: HaloHue.go,
          label: '${shape.phrase} in',
          value: ahead.value,
          unit: ahead.unit,
          line: next.text == Maneuver.plainText(next.angle) ? '' : next.text,
        );
      case RideMode.onRoute:
        final next = latest!.next;
        final metres = distanceAhead(nav);
        final ahead = _distance(metres);
        return _Guide(
          scene: HaloScene.turn(angle: 0, distance: metres),
          icon: OhIcons.turnStraight,
          iconLabel: 'Continue straight',
          hue: HaloHue.go,
          label: 'Straight on for',
          value: ahead.value,
          unit: ahead.unit,
          line: next == null
              ? nav.route!.destination
              : 'then ${next.text == Maneuver.plainText(next.angle) ? next.text.toLowerCase() : next.text}',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final halo = (width - 2 * Space.screen).clamp(200.0, 364.0);
    final dial = !nav.waitingForGps && (mode == RideMode.compass || mode == RideMode.free);
    final lost = haloLost
        ? RideBanner(
            icon: OhIcons.warning,
            color: oh.stray,
            text: TextSpan(
              text: nav.route != null
                  ? 'Halo out of reach. Reconnecting; your turns continue here on the phone.'
                  : 'Halo out of reach. Reconnecting; your ride continues here on the phone.',
              style: rideSans(oh, 15, 500, height: 1.3),
            ),
          )
        : null;
    final rain = this.rain;
    final wet = rain == null
        ? null
        : RideBanner(
            icon: OhIcons.rain,
            iconSize: 26,
            color: oh.rain,
            text: TextSpan(
              text: rain.minutes == 0 ? 'Rain now ' : 'Rain in ${rain.minutes} min ',
              style: rideSans(oh, 16, 600, height: 1.3),
              children: [
                TextSpan(
                  text: '· ${rain.intensity.name}, about ${rain.lastsMinutes} min',
                  style: rideSans(oh, 16, 400, height: 1.3, color: oh.soft),
                ),
              ],
            ),
          );
    final banner = lost ?? wet;

    return OhPage(
      padded: false,
      scroll: true,
      child: Padding(
        padding: const EdgeInsets.all(Space.screen),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?banner,
            if (dial)
              ..._dial(context, oh, halo, top: banner == null ? 0 : 12)
            else
              ..._turns(context, oh, halo, top: banner == null ? 28 : 12),
          ],
        ),
      ),
    );
  }

  /// A ride with a route: the shape of the turn in the ring, the distance under it.
  List<Widget> _turns(BuildContext context, Oh oh, double halo, {required double top}) {
    final guide = _guide();
    final color = oh.hue(guide.hue);
    final summary = nav.summary;
    final left = nav.remaining ?? (mode == RideMode.gps ? nav.route?.length : null);
    final time = nav.remainingTime;
    final figures = mode == RideMode.arrived
        ? (summary == null
              ? const <String>[]
              : [
                  '${_distance(summary.metrics.distance)}',
                  ' in ',
                  formatMinutes(summary.metrics.moving),
                ])
        : (left == null
              ? const <String>[]
              : [
                  '${_distance(left)}',
                  time == null ? ' left' : ' left · ',
                  if (time != null) formatMinutes(time),
                ]);

    return [
      SizedBox(height: top),
      Center(
        child: HaloSlot(
          size: halo,
          scene: _ring(guide.scene),
          child: HaloFace(
            size: halo,
            child: _Entrance(
              builder: (t) => Transform.scale(
                scale: 0.8 + 0.2 * t,
                child: Turned(
                  degrees: guide.turn,
                  child: AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    child: OhIcon.turn(
                      guide.icon,
                      key: ValueKey((guide.icon, guide.hue)),
                      size: halo * 160 / 364,
                      color: color,
                      label: guide.iconLabel,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      _Entrance(
        builder: (t) => Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: Opacity(
            opacity: t,
            child: Column(
              children: [
                Text(
                  guide.label,
                  textAlign: TextAlign.center,
                  style: rideSans(oh, 18, 500, color: oh.text2),
                ),
                const SizedBox(height: 4),
                Semantics(
                  header: true,
                  child: RideNumeral(guide.value, unit: guide.unit, size: guide.size),
                ),
                if (guide.line.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    guide.line,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: rideSans(oh, 28, 600, height: 1.15, spacing: -0.01),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 24),
      const Spacer(),
      if (mode == RideMode.wrongWay)
        ..._wrongWayActions(oh)
      else
        _footer(figures, mode == RideMode.arrived ? 'Done' : 'End ride', 150),
    ];
  }

  /// Carry on, or follow the route the other way. A route to a place cannot be reversed: it
  /// would lead away from it, so the second button ends the ride instead.
  List<Widget> _wrongWayActions(Oh oh) => [
    ButtonPair(
      RidePill('Ignore', strong: false, fontSize: 17, inset: 20, onTap: nav.ignoreWrongWay),
      nav.canReverse
          ? RidePill(
              'Reverse route',
              primary: true,
              fontSize: 17,
              inset: 20,
              onTap: nav.reverseRoute,
            )
          : RidePill('End ride', fontSize: 17, inset: 20, onTap: onEnd),
    ),
  ];

  Widget _footer(List<String> figures, String action, double minWidth) => Row(
    children: [
      Expanded(
        child: Padding(padding: const EdgeInsets.only(left: 8), child: RideFigures(figures)),
      ),
      const SizedBox(width: 12),
      RidePill(action, minWidth: minWidth, onTap: onEnd),
    ],
  );

  /// A ride without a route: a figure inside the ring. In compass mode a pointer shows
  /// where the place is; on a free ride the ring rests, as the device shows its own cards.
  List<Widget> _dial(BuildContext context, Oh oh, double halo, {required double top}) {
    final compass = mode == RideMode.compass ? nav.compass : null;
    final metrics = nav.metrics;
    final figure = _distance(compass?.distance ?? metrics.distance);
    final angle = compass?.pointerAngle;
    final scene = compass == null
        ? const HaloScene.idle()
        : (angle == null
              ? const HaloScene.searching()
              : HaloScene.compass((angle % 360).toDouble()));
    final speed = formatSpeed(metrics.speed, metric: metric);
    final average = formatSpeed(metrics.averageSpeed, metric: metric);

    return [
      SizedBox(height: top),
      Center(child: OhCaps(compass == null ? 'Free ride · no route' : 'Compass · no route')),
      const SizedBox(height: 24),
      Center(
        child: HaloSlot(
          size: halo,
          scene: _ring(scene),
          child: HaloFace(
            size: halo,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.square(dimension: halo),
                if (angle != null)
                  Positioned.fill(
                    child: Padding(
                      padding: EdgeInsets.all(halo * 44 / 364),
                      child: Turned(
                        degrees: (angle % 360).toDouble(),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: CustomPaint(
                            size: const Size(28, 20),
                            painter: _PointerPainter(oh.beam),
                          ),
                        ),
                      ),
                    ),
                  ),
                SizedBox(
                  width: halo * 0.6,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RideNumeral(figure.value, unit: figure.unit, size: 128, gap: 6, height: 0.9),
                      const SizedBox(height: 2),
                      OhCaps(compass == null ? 'ridden' : 'in a straight line'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 32),
      if (compass != null) ...[
        Semantics(
          header: true,
          child: Text(
            nav.toStart ? 'Start of ${nav.title}' : nav.title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: oh.headline(28),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          angle == null ? 'Ride on a little to find your heading.' : 'Follow the light.',
          textAlign: TextAlign.center,
          style: oh.lead.copyWith(height: 1.5),
        ),
      ] else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: RideStat(speed.value, 'Speed', unit: speed.unit)),
            const SizedBox(width: 16),
            Expanded(child: RideStat(average.value, 'Average speed', unit: average.unit)),
          ],
        ),
      const SizedBox(height: 24),
      const Spacer(),
      if (compass != null)
        _footer([compassPoint(compass.bearing), ' · ${compass.bearing.round() % 360}°'], 'End', 130)
      else
        _footer([formatDuration(metrics.moving), ' riding'], 'End ride', 150),
    ];
  }
}

/// The small triangle that rides round the inside of the ring in compass mode.
class _PointerPainter extends CustomPainter {
  const _PointerPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(14, 2)
      ..lineTo(26, 18)
      ..lineTo(2, 18)
      ..close(),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_PointerPainter oldDelegate) => oldDelegate.color != color;
}

/// Runs once from 0 to 1 in 180 ms when the riding screen opens; at 1 at once with reduced motion.
class _Entrance extends StatelessWidget {
  const _Entrance({required this.builder});

  final Widget Function(double t) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180),
    curve: Curves.easeOutCubic,
    builder: (context, t, _) => builder(t),
  );
}
