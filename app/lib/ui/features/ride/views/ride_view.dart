import 'package:flutter/material.dart';

import '../../../../alerts/rain.dart';
import '../../../../nav/format.dart';
import '../../../../nav/nav_controller.dart';
import '../../../../nav/ride_mode.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_face.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/halo/halo_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../view_models/ride_guide.dart';
import '../widgets/ride_parts.dart';

/// The riding screen while a ride is under way: the turn or the compass in the ring, the
/// figures under it, and the button that ends the ride.
class RideView extends StatelessWidget {
  const RideView({
    super.key,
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

  /// The ring mirrors the device: dark without it, and blue for a moment when rain is new.
  HaloScene _ring(HaloScene scene) {
    if (!haloReady) return const HaloScene.off();
    return rainOnRing ? const HaloScene.rain() : scene;
  }

  Quantity _distance(double metres) => formatDistance(metres, metric: metric);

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
    final guide = RideGuide.of(mode, nav, metric: metric);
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
            child: RideEntrance(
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
      RideEntrance(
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
                            painter: RidePointerPainter(oh.beam),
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
