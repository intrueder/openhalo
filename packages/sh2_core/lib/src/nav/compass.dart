import 'dart:typed_data';

import '../command_types.dart';
import '../commands.dart';
import 'geo.dart';
import 'guidance.dart';
import 'heading.dart';

/// What changed with one GPS fix in compass mode.
class CompassUpdate {
  CompassUpdate({
    required this.commands,
    required this.distance,
    required this.bearing,
    this.pointerAngle,
    this.arrived = false,
  });

  /// To send to the device, in order.
  final List<Uint8List> commands;

  /// Metres to the target in a straight line.
  final double distance;

  /// Direction of the target in degrees clockwise from north.
  final double bearing;

  /// Direction of the target relative to the direction of travel, in degrees, positive to the
  /// right. Null while the direction of travel is unknown.
  final int? pointerAngle;
  final bool arrived;
}

/// Leads to a place in a straight line: a pointer on the ring that always shows where the
/// target is. It needs no route and so no network; the official app called it "as the crow
/// flies".
class CompassGuidance {
  CompassGuidance({
    required this.target,
    required this.title,
    this.metric = true,
    this.cardMask = Sh2Commands.navCarouselMask,
    this.arrivalRadius = 30,
  });

  final GeoPoint target;

  /// Name of the target, shown on the display.
  final String title;
  bool metric;
  final int cardMask;
  final double arrivalRadius;

  /// Near white, so that the pointer reads as a beam and not as the orange "off route" one.
  static const color = HaloColor(0, 0, 255);

  final _heading = HeadingTracker();
  bool _arrived = false;
  double _distance = 0;
  int? _angle;

  /// Commands that announce the target on the device.
  List<Uint8List> start() => [
    Sh2Commands.navIntro(title),
    Sh2Commands.carouselPosition(0, cardMask),
  ];

  /// Commands that clear the pointer from the device.
  List<Uint8List> stop() => [Sh2Commands.navPointerOff(), Sh2Commands.navOff()];

  /// Content for the carousel's navigation card.
  Uint8List navigationCard() => navCardWithMask(
    Sh2Commands.navCard(
      distance: _distance.round(),
      angle: _angle ?? 0,
      text: title,
      metric: metric,
    ),
    cardMask,
  );

  CompassUpdate update(GpsFix fix) {
    final distance = _distance = Geo.distance(fix.position, target);
    final bearing = Geo.bearing(fix.position, target);
    if (_arrived) {
      return CompassUpdate(commands: const [], distance: distance, bearing: bearing, arrived: true);
    }
    _heading.add(fix);
    if (distance < arrivalRadius && fix.accuracy < 35) {
      _arrived = true;
      return CompassUpdate(
        commands: [
          ...stop(),
          Sh2Commands.playSound(Sh2Commands.arrivalTrack),
          Sh2Commands.navDestination(progress: 100, distance: 0, text: title, metric: metric),
        ],
        distance: distance,
        bearing: bearing,
        arrived: true,
      );
    }
    final heading = _heading.heading;
    final angle = _angle = heading == null ? null : Geo.turn(heading, bearing).round();
    return CompassUpdate(
      commands: [
        angle == null
            ? Sh2Commands.navPointerStandby(distance: distance.round(), text: title, metric: metric)
            : Sh2Commands.navPointer(
                angle: angle,
                distance: distance.round(),
                text: title,
                metric: metric,
                color: color,
              ),
      ],
      distance: distance,
      bearing: bearing,
      pointerAngle: angle,
    );
  }
}
