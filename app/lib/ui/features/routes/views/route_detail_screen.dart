import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../../../app/app_scope.dart';
import '../../../../nav/data/route_library.dart';
import '../../../../nav/format.dart';
import '../../../../nav/nav_controller.dart';
import '../../../../nav/nav_phase.dart';
import '../../../core/design_system.dart';
import '../../../core/theme/tokens.dart';
import '../../nav_shared/widgets/nav_parts.dart';
import '../widgets/route_parts.dart';

/// One saved route: its figures, its heights, and the two ways to ride it. The pencil renames or deletes it.
class RouteDetailScreen extends StatefulWidget {
  const RouteDetailScreen({super.key, required this.id});

  /// [SavedRoute.id] of the route to show.
  final String id;

  @override
  State<RouteDetailScreen> createState() => _RouteDetailScreenState();
}

class _RouteDetailScreenState extends State<RouteDetailScreen> {
  RouteLibrary? _library;
  NavController? _nav;
  RouteDetail? _detail;
  String? _error;

  /// The name and figures last seen, so the page keeps them while it closes after a delete.
  SavedRoute? _info;

  /// An easy cycling pace in metres per second, for a riding time before anyone has ridden.
  static const _pace = 4.5;

  static const _months = [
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
    'December', //
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_library != null) return;
    final scope = AppScope.of(context);
    final library = _library = scope.routes!; // The route shown is the library's.
    final nav = _nav = scope.nav;
    // For "The start is … from here".
    if (nav != null && nav.position == null) unawaited(nav.locate());
    unawaited(
      library
          .open(widget.id)
          .then(
            (detail) {
              if (mounted) setState(() => _detail = detail);
            },
            onError: (Object e) {
              if (mounted) setState(() => _error = e.toString());
            },
          ),
    );
  }

  void _edit(SavedRoute info) {
    final library = _library!;
    final name = TextEditingController(text: info.name);
    void save(BuildContext sheet) {
      unawaited(library.rename(info.id, name.text));
      Navigator.of(sheet).pop();
    }

    unawaited(
      showOhSheet<void>(
        context,
        builder: (sheet) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Name of the route', style: Oh.of(sheet).heading),
            const SizedBox(height: 14),
            OhField(
              controller: name,
              maxLength: 60,
              autofocus: true,
              onSubmitted: (_) => save(sheet),
            ),
            const SizedBox(height: 12),
            OhButton('Save', onTap: () => save(sheet)),
            const SizedBox(height: 8),
            OhButton(
              'Delete this route',
              kind: OhButtonKind.danger,
              icon: OhIcons.trash,
              onTap: () {
                Navigator.of(sheet).pop();
                Navigator.of(context).pop();
                unawaited(library.delete(info.id));
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final library = _library!;
    final nav = _nav;
    return ListenableBuilder(
      listenable: Listenable.merge([library, scope.settings, ?nav]),
      builder: (context, _) {
        final oh = Oh.of(context);
        final metric = scope.settings.metric;
        final info = _info = library.routes.where((r) => r.id == widget.id).firstOrNull ?? _info;
        if (info == null) {
          return OhPage(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const OhBar(title: 'Routes'),
                const SizedBox(height: 12),
                Text('This route is gone.', style: oh.lead),
              ],
            ),
          );
        }
        final detail = _detail;
        final profile = detail?.profile;
        final here = nav?.position?.position;
        final toStart = detail == null || here == null
            ? null
            : Geo.distance(here, detail.route.points.first);
        final working = nav?.phase == NavPhase.working;
        final ready = nav != null && detail != null && !working;
        final added = info.added;
        return OhPage(
          scroll: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OhBar(
                title: 'Routes',
                trailing: OhIconButton(
                  NavIcons.edit,
                  label: 'Rename or delete',
                  onTap: () => _edit(info),
                ),
              ),
              const SizedBox(height: 12),
              Semantics(header: true, child: Text(info.name, style: oh.headline(30))),
              const SizedBox(height: 6),
              Text(
                'Imported on ${added.day} ${_months[added.month - 1]} ${added.year}',
                style: oh.bodyMuted.copyWith(fontSize: 15, height: 1.4),
              ),
              const SizedBox(height: 28),
              NavStats([
                (distanceText(info.distance, metric: metric), 'Distance'),
                (formatMinutes(Duration(seconds: (info.distance / _pace).round())), 'Riding time'),
                (
                  info.climb == null ? '–' : formatHeight(info.climb!, metric: metric).toString(),
                  'Climb',
                ),
              ], gap: 24),
              const SizedBox(height: 32),
              const OhCaps('Elevation'),
              const SizedBox(height: 12),
              if (profile != null)
                ElevationChart(profile, metric: metric)
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 60),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _error ??
                          (detail == null ? 'Reading the file…' : 'This file has no heights.'),
                      style: oh.bodyMuted.copyWith(
                        fontSize: 15,
                        color: _error == null ? oh.text2 : oh.stray,
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              const SizedBox(height: 24),
              GoButton(
                working ? 'Finding the way to the start…' : 'Ride to the start',
                onTap: ready
                    ? () => startAndOpenRide(context, () => nav.startGpx(detail.route))
                    : null,
              ),
              const SizedBox(height: 10),
              FinePrint(
                toStart == null
                    ? 'Guidance starts at the start of the route.'
                    : 'The start is ${distanceText(toStart, metric: metric)} away.',
                center: true,
              ),
              const SizedBox(height: 10),
              OhButton(
                'Follow from where I am',
                kind: OhButtonKind.quiet,
                height: 48,
                onTap: ready
                    ? () => startAndOpenRide(
                        context,
                        () => nav.startGpx(detail.route, from: GpxStart.fromHere),
                      )
                    : null,
              ),
            ],
          ),
        );
      },
    );
  }
}
