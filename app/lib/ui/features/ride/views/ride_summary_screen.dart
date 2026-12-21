import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:sh2_core/sh2_core.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../app/app_scope.dart';
import '../../../../core/settings.dart';
import '../../../../nav/format.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/halo/halo_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../widgets/ride_parts.dart';

/// What a ride gives to another app: a line of text, and a picture of the summary when one
/// could be made.
class RideShare {
  const RideShare({required this.text, this.image});

  final String text;

  /// A PNG.
  final Uint8List? image;
}

typedef RideSharer = Future<void> Function(RideShare share);

/// Opens the phone's share sheet.
Future<void> shareRide(RideShare share) async {
  final image = share.image;
  await SharePlus.instance.share(
    image == null
        ? ShareParams(text: share.text)
        : ShareParams(
            text: share.text,
            files: [XFile.fromData(image, mimeType: 'image/png', name: 'openhalo-ride.png')],
            fileNameOverrides: const ['openhalo-ride.png'],
          ),
  );
}

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "Thursday 17 December · 18:04 to 18:42".
String rideWhen(RideSummary ride, {required bool is24h}) =>
    '${_weekdays[ride.start.weekday - 1]} ${ride.start.day} ${_months[ride.start.month - 1]} · '
    '${formatClock(ride.start, is24h: is24h)} to ${formatClock(ride.end, is24h: is24h)}';

/// The numbers of a finished ride and the line it drew.
class RideSummaryScreen extends StatefulWidget {
  const RideSummaryScreen({
    super.key,
    required this.ride,
    this.onDone,
    this.share = shareRide,
    this.notice,
    this.reveal = false,
  });

  final RideSummary ride;

  /// Leaves the summary; by default, goes back one screen.
  final VoidCallback? onDone;
  final RideSharer share;

  /// Something the rider should know, such as a ride that could not be saved.
  final String? notice;

  /// Opens the trace as a circle from where the halo was, as after a ride.
  final bool reveal;

  @override
  State<RideSummaryScreen> createState() => _RideSummaryScreenState();
}

class _RideSummaryScreenState extends State<RideSummaryScreen> {
  final _picture = GlobalKey();
  bool _sharing = false;

  /// The summary without its buttons, as a PNG at three times its size; null if it cannot be drawn.
  Future<Uint8List?> _capture() async {
    try {
      final boundary = _picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return bytes?.buffer.asUint8List();
    } on Object {
      return null;
    }
  }

  Future<void> _share(String text) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      await widget.share(RideShare(text: text, image: await _capture()));
    } on Object {
      // No app took it, or the sheet was closed: nothing to tell.
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => _page(context, settings),
    );
  }

  Widget _page(BuildContext context, AppSettings settings) {
    final oh = Oh.of(context);
    final ride = widget.ride;
    final metrics = ride.metrics;
    final metric = settings.metric;
    final distance = formatDistance(metrics.distance, metric: metric);
    final average = formatSpeed(metrics.averageSpeed, metric: metric);
    final top = formatSpeed(metrics.maxSpeed, metric: metric);
    final climb = formatHeight(metrics.climb, metric: metric);
    final riding = formatDuration(metrics.moving);
    final notice = widget.notice;

    return OhPage(
      padded: false,
      scroll: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RepaintBoundary(
            key: _picture,
            child: ColoredBox(
              color: oh.voidColor,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.screen, 28, Space.screen, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  ride.title,
                                  style: oh.heading,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(rideWhen(ride, is24h: settings.is24h), style: oh.small),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        const HaloSlot(size: 52, scene: HaloScene.progress(1)),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _Reveal(
                      enabled: widget.reveal,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(Radii.card),
                        child: Container(
                          height: 300,
                          color: oh.surface,
                          child: ride.trace.length < 2
                              ? Center(
                                  child: Text(
                                    'No line was recorded for this ride.',
                                    style: oh.small,
                                  ),
                                )
                              : Semantics(
                                  label: 'The line of the ride',
                                  child: CustomPaint(
                                    size: Size.infinite,
                                    painter: _TracePainter(ride.trace, oh),
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: RideNumeral(
                        distance.value,
                        unit: distance.unit,
                        size: 128,
                        height: 0.9,
                      ),
                    ),
                    const SizedBox(height: 28),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: RideStat(riding, 'Riding time')),
                        const SizedBox(width: 16),
                        Expanded(
                          child: RideStat(average.value, 'Average speed', unit: average.unit),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: RideStat(top.value, 'Top speed', unit: top.unit)),
                        const SizedBox(width: 16),
                        Expanded(child: RideStat(climb.value, 'Climb', unit: climb.unit)),
                      ],
                    ),
                    if (notice != null) ...[
                      const SizedBox(height: 20),
                      FinePrint(notice, color: oh.stray),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, 28),
            child: ButtonPair(
              OhButton(
                'Done',
                kind: OhButtonKind.secondary,
                height: 64,
                onTap: widget.onDone ?? () => Navigator.of(context).maybePop(),
              ),
              OhButton(
                'Share',
                icon: OhIcons.share,
                height: 64,
                onTap: () => _share(
                  '${ride.title}: $distance in $riding, ${average.value} ${average.unit} on average. '
                  'Guided by OpenHalo.',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens [child] as a growing circle: 420 ms, or at once with reduced motion.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled || MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) =>
          t == 1 ? child! : ClipPath(clipper: _CircleClipper(t), child: child),
      child: child,
    );
  }
}

class _CircleClipper extends CustomClipper<Path> {
  const _CircleClipper(this.t);

  final double t;

  @override
  Path getClip(Size size) => Path()
    ..addOval(
      Rect.fromCircle(center: size.center(Offset.zero), radius: size.longestSide * 0.71 * t),
    );

  @override
  bool shouldReclip(_CircleClipper oldClipper) => oldClipper.t != t;
}

/// The line ridden, fitted into the panel with north up: a soft glow under a bright line, an
/// open dot where the ride began and a filled one where it ended.
class _TracePainter extends CustomPainter {
  _TracePainter(this.trace, this.oh);

  final List<GeoPoint> trace;
  final Oh oh;

  @override
  void paint(Canvas canvas, Size size) {
    // A quiet grid gives the line a ground to lie on without pretending to be a map.
    final grid = Paint()
      ..color = oh.line.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    const cell = 26.0;
    for (var x = size.width / 2 % cell; x < size.width; x += cell) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = size.height / 2 % cell; y < size.height; y += cell) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // Flat metres around the middle of the ride: exact enough for a line a few km long.
    final latitudes = trace.map((p) => p.latitude), longitudes = trace.map((p) => p.longitude);
    final south = latitudes.reduce(math.min), north = latitudes.reduce(math.max);
    final west = longitudes.reduce(math.min), east = longitudes.reduce(math.max);
    final shrink = math.cos((south + north) / 2 * math.pi / 180);
    final spanX = math.max((east - west) * shrink, 1e-9), spanY = math.max(north - south, 1e-9);
    const margin = 36.0;
    final scale = math.min((size.width - 2 * margin) / spanX, (size.height - 2 * margin) / spanY);
    Offset place(GeoPoint p) => Offset(
      size.width / 2 + ((p.longitude - (west + east) / 2) * shrink) * scale,
      size.height / 2 - (p.latitude - (south + north) / 2) * scale,
    );

    final points = trace.map(place).toList();
    final line = Path()..addPolygon(points, false);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(
        line,
        stroke
          ..color = oh.go.withValues(alpha: 0.22)
          ..strokeWidth = 14,
      )
      ..drawPath(
        line,
        stroke
          ..color = oh.go
          ..strokeWidth = 4.5,
      )
      ..drawCircle(points.first, 6.5, Paint()..color = oh.surface)
      ..drawCircle(
        points.first,
        6.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = oh.text,
      )
      ..drawCircle(points.last, 9.5, Paint()..color = oh.surface)
      ..drawCircle(points.last, 7, Paint()..color = oh.go);
  }

  @override
  bool shouldRepaint(_TracePainter oldDelegate) =>
      oldDelegate.trace != trace || oldDelegate.oh != oh;
}
