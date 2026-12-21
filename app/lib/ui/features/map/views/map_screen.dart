import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/app_scope.dart';
import '../../../../app/routes.dart';
import '../../../../core/settings.dart';
import '../../../../nav/data/map_tiles.dart';
import '../../../../nav/format.dart';
import '../../../../nav/nav_controller.dart';
import '../../../../nav/nav_phase.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/halo/halo_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../../nav_shared/widgets/nav_parts.dart';
import '../widgets/map_style.dart';
import '../widgets/oh_map.dart';

/// The map before a ride: the routes on show, or a place to press
/// and hold for a pin that a route or the compass can lead to.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  NavController? _nav;

  /// Opened over a route preview, which is still there on the way back.
  bool _overPreview = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_nav != null) return;
    final nav = _nav = AppScope.of(context).nav!; // The map shows the controller's place and route.
    _overPreview = nav.phase == NavPhase.preview;
    if (nav.position == null) unawaited(nav.locate());
  }

  /// On the way back, what was picked on the map goes; a preview opened before it stays.
  void _onPop(bool didPop) {
    final nav = _nav!;
    if (didPop && !(_overPreview && nav.phase == NavPhase.preview)) nav.clear();
  }

  void _chooseLook(AppSettings settings) {
    unawaited(
      showOhSheet<void>(
        context,
        builder: (context) => ListenableBuilder(
          listenable: settings,
          builder: (context, _) {
            final oh = Oh.of(context);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Map style', style: oh.heading),
                const SizedBox(height: 14),
                OhSegments<MapLook>(
                  options: const {MapLook.dim: 'Dim', MapLook.standard: 'Standard'},
                  value: settings.mapLook,
                  onChanged: settings.setMapLook,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final nav = _nav!;
    final settings = scope.settings;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) => _onPop(didPop),
      child: ListenableBuilder(
        listenable: Listenable.merge([nav, settings]),
        builder: (context, _) {
          final oh = Oh.of(context);
          final phase = nav.phase;
          final place = nav.destination;
          final preview = phase == NavPhase.preview;
          final headingUp = settings.mapHeadingUp;
          // The course only means something at speed; standing still, north stays up.
          final rotation = headingUp ? -(nav.position?.course ?? 0) : 0.0;
          final direction = headingUp ? 'Heading up' : 'North up';
          final attribution = context.mapTiles.attribution;
          final safe = MediaQuery.paddingOf(context);
          return Scaffold(
            backgroundColor: oh.voidColor,
            body: Stack(
              children: [
                Positioned.fill(
                  child: OhMap(
                    line: preview ? nav.option?.route.points : null,
                    others: [
                      if (preview)
                        for (final (i, o) in nav.options.indexed)
                          if (i != nav.selected) o.route.points,
                    ],
                    position: nav.position?.position,
                    pin: preview ? null : place?.position,
                    rotation: rotation,
                    onLongPress: nav.dropPin,
                    padding: EdgeInsets.fromLTRB(48, safe.top + 132, 48, safe.bottom + 330),
                  ),
                ),
                Positioned.fill(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(Space.screen, safe.top + 28, Space.screen, 0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Round(
                              OhIcons.back,
                              label: 'Back',
                              onTap: () => Navigator.of(context).maybePop(),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Semantics(
                                    button: true,
                                    label: 'Map direction: $direction. Tap to switch.',
                                    excludeSemantics: true,
                                    child: Press(
                                      onTap: () => settings.setMapHeadingUp(!headingUp),
                                      child: Container(
                                        padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
                                        decoration: _floating(oh, BorderRadius.circular(36)),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            // The halo docks here and points north.
                                            HaloSlot(
                                              size: 40,
                                              scene: HaloScene.compass(rotation % 360),
                                            ),
                                            const SizedBox(width: 10),
                                            Flexible(
                                              child: Text(
                                                direction,
                                                style: oh.label.copyWith(fontSize: 14, height: 1.3),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  _Round(
                                    OhIcons.layers,
                                    label: 'Map style',
                                    onTap: () => _chooseLook(settings),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (attribution != null)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Container(
                            margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: oh.voidColor.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              attribution,
                              style: oh.small.copyWith(fontSize: 12, height: 1.3),
                            ),
                          ),
                        ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.sizeOf(context).height * 0.62,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            color: oh.surface,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(Radii.card),
                            ),
                          ),
                          child: SingleChildScrollView(
                            padding: EdgeInsets.fromLTRB(
                              Space.screen,
                              22,
                              Space.screen,
                              28 + safe.bottom,
                            ),
                            child: _panel(context, nav, settings),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _panel(BuildContext context, NavController nav, AppSettings settings) {
    final oh = Oh.of(context);
    final place = nav.destination;
    final title = oh.heading.copyWith(fontSize: 22, height: 1.25);
    final detail = oh.bodyMuted.copyWith(fontSize: 15, height: 1.4);
    Widget head(String text) => Semantics(header: true, child: Text(text, style: title));
    const hint = FinePrint('Hold on the map to drop a pin.', center: true);

    final compassHere = OhButton(
      'Compass here',
      kind: OhButtonKind.secondary,
      height: 68,
      onTap: () => startAndOpenRide(context, nav.startCompass),
    );

    switch (nav.phase) {
      case NavPhase.preview:
        final option = nav.option;
        final count = nav.options.length;
        final climb = option?.climb;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: head(place?.name ?? '')),
                const SizedBox(width: 12),
                Semantics(
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      unawaited(HapticFeedback.selectionClick());
                      unawaited(context.open<void>(AppRoute.routeOptions));
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                      child: Align(
                        widthFactor: 1,
                        alignment: Alignment.centerRight,
                        child: Text(count == 1 ? 'Riding style' : '$count routes', style: detail),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            NavStats(
              [
                (
                  option == null ? '–' : distanceText(option.distance, metric: settings.metric),
                  'Distance',
                ),
                (option == null ? '–' : formatMinutes(option.time), 'Riding time'),
                (
                  climb == null ? '–' : formatHeight(climb, metric: settings.metric).toString(),
                  'Climb',
                ),
              ],
              size: 26,
              gap: 24,
              alignment: Alignment.centerLeft,
            ),
            const SizedBox(height: 20),
            GoButton(
              'Start ride',
              onTap: option == null ? null : () => startAndOpenRide(context, nav.startRide),
            ),
            const SizedBox(height: 14),
            hint,
          ],
        );

      case NavPhase.pinned:
        final straight = nav.straightLine;
        final where = [
          if (place!.detail.isNotEmpty) place.detail,
          if (straight != null)
            '${distanceText(straight, metric: settings.metric)} in a straight line',
        ].join(' · ');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            head(place.name),
            if (where.isNotEmpty) ...[const SizedBox(height: 6), Text(where, style: detail)],
            const SizedBox(height: 20),
            ButtonPair(
              compassHere,
              OhButton('Route here', height: 68, onTap: () => nav.choose(place)),
            ),
          ],
        );

      case NavPhase.offline when place != null:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            head(place.name),
            const SizedBox(height: 6),
            Text(
              'Offline. The route loads when you are back online; the compass works without it.',
              style: detail,
            ),
            const SizedBox(height: 20),
            ButtonPair(compassHere, OhButton('Try again', height: 68, onTap: nav.retry)),
          ],
        );

      case NavPhase.working when place != null:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            head(place.name),
            const SizedBox(height: 6),
            Text('Working out the route…', style: detail),
          ],
        );

      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (nav.error != null) ...[
              Text(
                nav.error!,
                textAlign: TextAlign.center,
                style: detail.copyWith(color: oh.stray),
              ),
              const SizedBox(height: 10),
            ],
            hint,
          ],
        );
    }
  }
}

/// A round 56 control that floats on the map.
class _Round extends StatelessWidget {
  const _Round(this.icon, {required this.label, required this.onTap});

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      label: label,
      child: Press(
        onTap: onTap,
        child: Container(
          width: 56,
          height: 56,
          decoration: _floating(oh, BorderRadius.circular(Radii.card)),
          child: Center(child: OhIcon(icon, color: oh.text)),
        ),
      ),
    );
  }
}

/// The look of a control that floats on the map. The light map's land is the raised colour
/// itself, so there the control is white and lifted by a soft shadow.
BoxDecoration _floating(Oh oh, BorderRadius radius) => BoxDecoration(
  color: oh.light ? oh.surface : oh.raised,
  borderRadius: radius,
  boxShadow: oh.light
      ? [
          BoxShadow(
            color: oh.text.withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ]
      : const [],
);
