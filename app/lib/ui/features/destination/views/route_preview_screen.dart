import 'package:flutter/material.dart';

import '../../../../app/app_scope.dart';
import '../../../../app/routes.dart';
import '../../../../nav/format.dart';
import '../../../../nav/nav_controller.dart';
import '../../../../nav/nav_phase.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_face.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/halo/halo_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../../nav_shared/widgets/nav_parts.dart';

/// The route to the chosen place in three figures, and the button that starts the ride. The map and the other ways there are one tap away.
class RoutePreviewScreen extends StatefulWidget {
  const RoutePreviewScreen({super.key, this.clock});

  /// The time of day, for "Arrive around"; the phone's clock by default.
  final DateTime Function()? clock;

  @override
  State<RoutePreviewScreen> createState() => _RoutePreviewScreenState();
}

class _RoutePreviewScreenState extends State<RoutePreviewScreen> {
  NavController? _nav;
  ModalRoute<Object?>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    if (_nav != null) return;
    // The route shown is the controller's.
    _nav = AppScope.of(context).nav!..addListener(_leaveWithoutRoutes);
  }

  @override
  void dispose() {
    _nav?.removeListener(_leaveWithoutRoutes);
    super.dispose();
  }

  /// There is nothing to preview once the routes are gone: the network failed while the style
  /// changed, or another place was picked on the map and dropped again. The search screen
  /// underneath shows what happened.
  void _leaveWithoutRoutes() {
    if (!mounted || !(_route?.isCurrent ?? true)) return;
    const staying = {NavPhase.preview, NavPhase.working, NavPhase.riding};
    if (!staying.contains(_nav!.phase)) Navigator.of(context).pop();
  }

  /// Opens a screen over this one and, back from it, checks that there is still a route.
  Future<void> _open(AppRoute route) async {
    await context.open<void>(route);
    _leaveWithoutRoutes();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final nav = _nav!;
    final settings = scope.settings;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && nav.phase == NavPhase.preview) nav.clear();
      },
      child: ListenableBuilder(
        listenable: Listenable.merge([nav, settings]),
        builder: (context, _) {
          final oh = Oh.of(context);
          final k = screenScale(context);
          final place = nav.destination;
          final option = nav.option;
          final distance = option == null
              ? null
              : formatDistance(option.distance, metric: settings.metric);
          final arrival = option == null ? null : (widget.clock ?? DateTime.now)().add(option.time);
          final count = nav.options.length;
          return OhPage(
            scroll: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 48,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Transform.translate(
                      offset: const Offset(-12, 0),
                      child: OhIconButton(
                        OhIcons.back,
                        label: 'Back',
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Semantics(header: true, child: Text(place?.name ?? '', style: oh.headline(30))),
                if (place != null && place.detail.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(place.detail, style: oh.bodyMuted.copyWith(height: 1.3)),
                ],
                const SizedBox(height: 36),
                Center(
                  child: HaloSlot(
                    size: 300 * k,
                    scene: HaloScene.turn(angle: 0, distance: 300),
                    child: HaloFace(
                      size: 300 * k,
                      child: OhNumeral(
                        distance?.value ?? '–',
                        unit: distance?.unit,
                        size: 104 * k,
                        caption: 'By bike',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                NavStats([
                  (option == null ? '–' : formatMinutes(option.time), 'Riding time'),
                  (
                    arrival == null ? '–' : formatClock(arrival, is24h: settings.is24h),
                    'Arrive around',
                  ),
                  (option == null ? '–' : '${option.turns}', 'Turns'),
                ]),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OhButton(
                        'Map',
                        kind: OhButtonKind.quiet,
                        icon: OhIcons.map,
                        onTap: () => _open(AppRoute.map),
                      ),
                    ),
                    Expanded(
                      child: OhButton(
                        count > 1 ? '$count routes' : 'Riding style',
                        kind: OhButtonKind.quiet,
                        icon: OhIcons.route,
                        onTap: () => _open(AppRoute.routeOptions),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                const SizedBox(height: 16),
                GoButton(
                  'Start ride',
                  height: 76,
                  fontSize: 20,
                  onTap: option == null ? null : () => startAndOpenRide(context, nav.startRide),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
