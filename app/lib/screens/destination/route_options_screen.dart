import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../nav/format.dart';
import '../../nav/nav_controller.dart';
import '../../nav/routing.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'nav_parts.dart';

/// The riding style and the ways to the destination that it gives.
class RouteOptionsScreen extends StatelessWidget {
  const RouteOptionsScreen({super.key});

  static const _styles = {
    RidingStyle.city: 'City',
    RidingStyle.road: 'Road',
    RidingStyle.trails: 'Trails',
  };

  static String _about(RidingStyle style) => switch (style) {
    RidingStyle.city => 'City keeps to bike lanes and quiet streets.',
    RidingStyle.road => 'Road takes the direct way on paved roads, hills included.',
    RidingStyle.trails => 'Trails looks for paths and tracks away from traffic.',
  };

  /// What the first option is: the routing service's best for the style.
  static String _best(RidingStyle style) => switch (style) {
    RidingStyle.city => 'Quietest',
    RidingStyle.road => 'Most direct',
    RidingStyle.trails => 'Most off-road',
  };

  static String _word(RouteTrait trait) => switch (trait) {
    RouteTrait.fastest => 'Fastest',
    RouteTrait.shortest => 'Shortest',
    RouteTrait.flattest => 'Flattest',
  };

  static String _count(int ways) => switch (ways) {
    1 => 'One way there',
    2 => 'Two ways there',
    3 => 'Three ways there',
    _ => '$ways ways there',
  };

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final nav = scope.get<NavController>();
    final settings = scope.settings;
    return ListenableBuilder(
      listenable: Listenable.merge([nav, settings]),
      builder: (context, _) {
        final oh = Oh.of(context);
        final options = nav.options;
        final traits = routeTraits(options);
        final working = nav.phase == NavPhase.working;
        final offline = nav.phase == NavPhase.offline;
        final ready = nav.phase == NavPhase.preview && nav.option != null;
        return OhPage(
          scroll: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OhBar(title: nav.destination?.name ?? 'Route'),
              const SizedBox(height: 20),
              const OhCaps('Riding style'),
              const SizedBox(height: 12),
              Semantics(
                label: 'Riding style',
                container: true,
                child: OhSegments<RidingStyle>(
                  options: _styles,
                  value: nav.style,
                  onChanged: working ? null : nav.setStyle,
                ),
              ),
              const SizedBox(height: 10),
              Text(_about(nav.style), style: oh.small.copyWith(color: oh.text3)),
              const SizedBox(height: 32),
              Semantics(
                header: true,
                liveRegion: true,
                child: OhCaps(
                  working
                      ? 'Working out the routes'
                      : (offline ? 'No connection' : _count(options.length)),
                ),
              ),
              const SizedBox(height: 12),
              if (offline)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Could not load routes. Retries when you are back online.',
                    style: oh.bodyMuted.copyWith(fontSize: 15, height: 1.45),
                  ),
                ),
              if (nav.error != null && !working)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    nav.error!,
                    style: oh.bodyMuted.copyWith(fontSize: 15, height: 1.45, color: oh.stray),
                  ),
                ),
              Opacity(
                opacity: ready ? 1 : 0.38,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (i, option) in options.indexed) ...[
                      if (i > 0) const SizedBox(height: 4),
                      _Way(
                        option: option,
                        title: i == 0
                            ? _best(nav.style)
                            : (traits[i].isEmpty ? 'Another way' : _word(traits[i].first)),
                        detail: [
                          ...(i == 0 ? traits[i] : traits[i].skip(1)).map(_word),
                          option.turns == 1 ? '1 turn' : '${option.turns} turns',
                        ].join(' · '),
                        selected: i == nav.selected,
                        metric: settings.metric,
                        onTap: ready ? () => nav.selectOption(i) : null,
                      ),
                    ],
                  ],
                ),
              ),
              const Spacer(),
              const SizedBox(height: 20),
              if (offline)
                OhButton('Try again', height: 72, onTap: nav.retry)
              else
                GoButton(
                  'Start ride',
                  onTap: ready ? () => startAndOpenRide(context, nav.startRide) : null,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// One way there: a radio mark, what sets it apart, and its distance, time and climb.
class _Way extends StatelessWidget {
  const _Way({
    required this.option,
    required this.title,
    required this.detail,
    required this.selected,
    required this.metric,
    required this.onTap,
  });

  final RouteOption option;
  final String title;
  final String detail;
  final bool selected;
  final bool metric;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final distance = formatDistance(option.distance, metric: metric);
    final minutes = option.time.inSeconds <= 60 ? 1 : (option.time.inSeconds / 60).round();
    final climb = option.climb == null ? null : formatHeight(option.climb!, metric: metric);
    return Semantics(
      button: true,
      selected: selected,
      label:
          '$title, $detail, $distance, ${formatMinutes(option.time)}'
          '${climb == null ? '' : ', ${climb.value} ${climb.unit} of climb'}',
      excludeSemantics: true,
      child: Press(
        onTap: onTap,
        child: AnimatedContainer(
          duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180),
          constraints: const BoxConstraints(minHeight: 84),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: selected ? oh.raised : oh.raised.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: selected ? oh.go : oh.text3, width: 2),
                ),
                child: selected
                    ? Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: oh.go),
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: oh.rowTitle.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(detail, style: oh.small),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              _Figure(distance.value, distance.unit),
              const SizedBox(width: 14),
              minutes < 60
                  ? _Figure('$minutes', 'min')
                  : _Figure('${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}', 'h'),
              const SizedBox(width: 14),
              _Figure(climb?.value ?? '–', '${climb?.unit ?? (metric ? 'm' : 'ft')} up'),
            ],
          ),
        ),
      ),
    );
  }
}

/// A figure with its unit under it, right-aligned in a column 44 wide.
class _Figure extends StatelessWidget {
  const _Figure(this.value, this.unit);

  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return SizedBox(
      width: 44,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              maxLines: 1,
              style: oh.num(22, weight: 500).copyWith(height: 1.2, letterSpacing: 0),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(unit, maxLines: 1, style: oh.small.copyWith(fontSize: 11, height: 1.3)),
          ),
        ],
      ),
    );
  }
}
