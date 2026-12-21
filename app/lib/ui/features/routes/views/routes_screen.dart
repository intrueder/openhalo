import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../../../app/app_scope.dart';
import '../../../../nav/data/gpx_picker.dart';
import '../../../../nav/data/route_library.dart';
import '../../../../nav/format.dart';
import '../../../../nav/gpx.dart';
import '../../../core/design_system.dart';
import '../../../core/theme/tokens.dart';
import '../../nav_shared/widgets/nav_parts.dart';
import '../widgets/route_parts.dart';
import 'route_detail_screen.dart';

/// The GPX routes kept on this phone, and the way to add one.
class RoutesScreen extends StatefulWidget {
  const RoutesScreen({super.key, this.pick = pickGpxFile});

  /// Asks the rider for a file; the phone's file browser by default.
  final PickGpx pick;

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  /// The line of each route, read from its file once, for the thumbnails.
  final _lines = <String, Future<List<GeoPoint>?>>{};
  String? _error;
  bool _importing = false;

  Future<List<GeoPoint>?> _line(RouteLibrary library, String id) => _lines[id] ??= library
      .open(id)
      .then<List<GeoPoint>?>(
        (detail) => detail.line,
        onError: (Object _) => null, // A file that went missing has no shape; its page says why.
      );

  Future<void> _import(RouteLibrary library) async {
    setState(() {
      _error = null;
      _importing = true;
    });
    String? error;
    try {
      final picked = await widget.pick();
      if (picked != null) {
        await library.importGpx(picked.text, fileName: picked.name);
        unawaited(HapticFeedback.lightImpact());
      }
    } on GpxException catch (e) {
      error = e.message;
    } on Object {
      error = 'This file could not be opened.';
    }
    if (!mounted) return;
    setState(() {
      _error = error;
      _importing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final library = scope.routes!; // The list is the library's.
    return ListenableBuilder(
      listenable: Listenable.merge([library, scope.settings]),
      builder: (context, _) {
        final oh = Oh.of(context);
        final metric = scope.settings.metric;
        final routes = library.routes;
        return OhPage(
          scroll: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const OhBar(title: 'Routes'),
              const SizedBox(height: 20),
              OhButton(
                _importing ? 'Reading the file…' : 'Import a GPX file',
                kind: OhButtonKind.secondary,
                icon: NavIcons.importFile,
                height: 64,
                onTap: _importing ? null : () => _import(library),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: oh.small.copyWith(fontSize: 14, color: oh.stray),
                  ),
                ),
              ],
              if (routes.isEmpty) ...[
                const Spacer(),
                const SizedBox(height: 28),
                Semantics(
                  header: true,
                  child: Text(
                    'No routes yet',
                    textAlign: TextAlign.center,
                    style: oh.headline(26).copyWith(height: 1.15),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 300),
                    child: Text(
                      'Import a GPX file to ride it turn by turn.',
                      textAlign: TextAlign.center,
                      style: oh.lead.copyWith(height: 1.5),
                    ),
                  ),
                ),
                const Spacer(),
              ] else ...[
                const SizedBox(height: 32),
                const OhCaps('Saved'),
                const SizedBox(height: 8),
                for (final route in routes)
                  OhRow(
                    key: ValueKey(route.id),
                    title: route.name,
                    detail: [
                      distanceText(route.distance, metric: metric),
                      if (route.climb != null)
                        '${formatHeight(route.climb!, metric: metric)} climb',
                    ].join(' · '),
                    minHeight: 76,
                    leading: FutureBuilder(
                      future: _line(library, route.id),
                      builder: (context, line) => RouteThumbnail(line.data),
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => RouteDetailScreen(id: route.id)),
                    ),
                  ),
                const Spacer(),
              ],
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }
}
