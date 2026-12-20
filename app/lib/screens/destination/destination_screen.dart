import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../app_scope.dart';
import '../../nav/format.dart';
import '../../nav/nav_controller.dart';
import '../../nav/recents.dart';
import '../../nav/route_library.dart';
import '../../nav/routing.dart';
import '../../ui/halo.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../home/home_parts.dart';
import '../map/map_screen.dart';
import '../routes/routes_screen.dart';
import 'nav_parts.dart';
import 'route_preview_screen.dart';

/// "Where to?": the search field with the last destinations under it, then the places found
/// (or, when offline, a note saying so). Choosing a place opens the route preview. The map, a ride with no destination and the saved routes start here too.
class DestinationScreen extends StatefulWidget {
  const DestinationScreen({super.key, this.clock});

  /// The time of day, for "Arrive around"; the phone's clock by default.
  final DateTime Function()? clock;

  @override
  State<DestinationScreen> createState() => _DestinationScreenState();
}

class _DestinationScreenState extends State<DestinationScreen> {
  final _query = TextEditingController();
  NavController? _nav;
  Recents? _recents;
  ModalRoute<Object?>? _route;
  Timer? _typing;

  /// The words of the latest search; the results belong to them.
  String _searched = '';
  bool _previewOpen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    if (_nav != null) return;
    final scope = AppScope.of(context);
    final nav = _nav = scope.get<NavController>();
    _recents = scope.maybe<Recents>() ?? nav.recents;
    nav.addListener(_onNav);
    // For the distances of the list; the list does without when there is no position.
    unawaited(nav.locate());
  }

  @override
  void dispose() {
    _typing?.cancel();
    _nav?.removeListener(_onNav);
    _query.dispose();
    super.dispose();
  }

  /// Opens the preview when routes arrive while this screen is in front: after a tap on a
  /// place, or when a route that failed offline gets through by itself.
  void _onNav() {
    if (!mounted || _previewOpen || !(_route?.isCurrent ?? true)) return;
    if (_nav!.phase == NavPhase.preview) unawaited(_openPreview());
  }

  Future<void> _openPreview() async {
    _previewOpen = true;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => RoutePreviewScreen(clock: widget.clock)));
    _previewOpen = false;
  }

  void _onChanged(String text) {
    _typing?.cancel();
    setState(() {});
    // The search service is a shared, free one: ask once the rider pauses, not for each letter.
    if (text.trim().length >= 3) {
      _typing = Timer(const Duration(milliseconds: 600), () => _search(text));
    }
  }

  void _search(String text) {
    _typing?.cancel();
    final words = text.trim();
    if (words.isEmpty) return;
    _searched = words;
    unawaited(_nav!.search(words));
  }

  void _clearQuery() {
    _typing?.cancel();
    _query.clear();
    _searched = '';
    _nav!.clear();
    setState(() {});
  }

  Future<void> _push(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  void _forget(Place place) {
    final recents = _recents;
    if (recents == null) return;
    unawaited(
      showOhSheet<void>(
        context,
        builder: (sheet) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(place.name, style: Oh.of(sheet).heading),
            const SizedBox(height: 14),
            OhButton(
              'Remove from recent places',
              kind: OhButtonKind.danger,
              onTap: () {
                unawaited(recents.remove(place));
                Navigator.of(sheet).pop();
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
    final nav = _nav!;
    return PopScope(
      // Leaving ends the search: nothing keeps retrying behind Home.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) nav.clear();
      },
      child: ListenableBuilder(
        listenable: Listenable.merge([nav, scope.settings, ?_recents]),
        builder: (context, _) {
          final offline = nav.phase == NavPhase.offline;
          final working = nav.phase == NavPhase.working;
          return OhPage(
            scroll: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      Transform.translate(
                        offset: const Offset(-12, 0),
                        child: OhIconButton(
                          OhIcons.back,
                          label: 'Back',
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                      const Spacer(),
                      // The halo of Home lands here; it circles while the app waits for an answer.
                      HaloSlot(
                        size: 44,
                        scene: working ? const HaloScene.searching() : const HaloScene.idle(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _SearchField(
                  controller: _query,
                  enabled: !offline,
                  onChanged: _onChanged,
                  onSubmitted: _search,
                  onClear: _clearQuery,
                ),
                ...offline
                    ? _offline(context, nav)
                    : _content(context, nav, scope.settings.metric, working),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _content(BuildContext context, NavController nav, bool metric, bool working) {
    final oh = Oh.of(context);
    final searched = _query.text.trim().isNotEmpty && _searched.isNotEmpty;
    final places = searched ? nav.results : (_recents?.places ?? const <Place>[]);
    final here = nav.position?.position;
    final routing = working && nav.destination != null;

    final String heading;
    if (routing) {
      heading = 'Working out the route';
    } else if (searched) {
      heading = working
          ? 'Searching'
          : (places.length == 1 ? '1 place' : '${places.length} places');
    } else {
      heading = 'Recent';
    }

    final shortcuts = Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        _Shortcut(OhIcons.map, 'Map', onTap: () => _push(const MapScreen())),
        _Shortcut(
          OhIcons.north,
          'Free ride',
          onTap: () => startAndOpenRide(context, nav.startFreeRide),
        ),
        if (AppScope.of(context).maybe<RouteLibrary>() != null)
          _Shortcut(OhIcons.route, 'Routes', onTap: () => _push(const RoutesScreen())),
      ],
    );

    if (places.isEmpty && !working) {
      final nothingFound = searched || nav.error != null;
      return [
        const Spacer(),
        Center(
          child: StaticHalo(
            size: 200 * screenScale(context),
            scene: nothingFound ? const HaloScene.off() : HaloScene.turn(angle: 0, distance: 300),
          ),
        ),
        const SizedBox(height: 28),
        _Message(
          nothingFound ? 'Nothing found' : 'Nowhere yet',
          nothingFound ? (nav.error ?? 'No place found.') : 'Your recent places show here.',
        ),
        const Spacer(),
        const SizedBox(height: 20),
        shortcuts,
      ];
    }

    return [
      const SizedBox(height: 36),
      Semantics(header: true, liveRegion: true, child: OhCaps(heading)),
      const SizedBox(height: 8),
      if (nav.error != null && !working) ...[
        Text(nav.error!, style: oh.small.copyWith(fontSize: 14, height: 1.4, color: oh.stray)),
        const SizedBox(height: 4),
      ],
      for (final place in places)
        PlaceRow(
          place,
          distance: here == null
              ? null
              : formatDistance(Geo.distance(here, place.position), metric: metric),
          onTap: working ? null : () => nav.choose(place),
          onLongPress: searched ? null : () => _forget(place),
        ),
      const Spacer(),
      const SizedBox(height: 20),
      shortcuts,
      const SizedBox(height: 16),
      if (searched)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: FinePrint('Search by Photon · © OpenStreetMap contributors', center: true),
        ),
    ];
  }

  List<Widget> _offline(BuildContext context, NavController nav) {
    final oh = Oh.of(context);
    final place = nav.destination;
    final size = 200 * screenScale(context);
    return [
      const Spacer(),
      const SizedBox(height: 20),
      Center(
        child: Stack(
          alignment: Alignment.center,
          children: [
            StaticHalo(size: size, scene: const HaloScene.off()),
            OhIcon(NavIcons.offline, size: 56, stroke: 1.5, color: oh.stray),
          ],
        ),
      ),
      const SizedBox(height: 28),
      const _Message(
        'Offline',
        'Search and routes need the internet. Everything else works.',
        width: 310,
      ),
      const Spacer(),
      const SizedBox(height: 20),
      OhButton('Try again', height: 64, onTap: nav.retry),
      const SizedBox(height: 6),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: const Center(child: FinePrint('Retries when you are back online.', center: true)),
      ),
      // A place already chosen needs no route: the compass leads there without the network.
      if (place != null)
        OhButton(
          'Ride to ${place.name} by compass',
          kind: OhButtonKind.quiet,
          icon: OhIcons.compass,
          onTap: () => startAndOpenRide(context, nav.startCompass),
        ),
    ];
  }
}

/// The search field: a tall pill ringed in green while it can be typed in.
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.enabled,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final style = oh.body.copyWith(fontSize: 18, fontWeight: FontWeight.w500);
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Container(
        constraints: const BoxConstraints(minHeight: 68),
        padding: const EdgeInsets.only(left: 22),
        decoration: BoxDecoration(
          color: oh.raised,
          borderRadius: BorderRadius.circular(34),
          border: Border.all(color: enabled ? oh.go : Colors.transparent, width: 2),
          boxShadow: enabled && !oh.light
              ? [BoxShadow(color: oh.go.withValues(alpha: 0.22), blurRadius: 28)]
              : const [],
        ),
        child: Row(
          children: [
            OhIcon(OhIcons.pin, color: oh.go, stroke: 2),
            const SizedBox(width: 14),
            Expanded(
              child: Semantics(
                label: 'Destination',
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  textInputAction: TextInputAction.search,
                  autocorrect: false,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  style: style,
                  cursorColor: oh.text,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: 'Where to?',
                    hintStyle: style.copyWith(color: oh.text3),
                  ),
                ),
              ),
            ),
            if (controller.text.isNotEmpty && enabled)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: OhIconButton(OhIcons.close, label: 'Clear', onTap: onClear),
              )
            else
              const SizedBox(width: 22),
          ],
        ),
      ),
    );
  }
}

/// The title and paragraph in the middle of an empty or offline screen.
class _Message extends StatelessWidget {
  const _Message(this.title, this.text, {this.width = 300});

  final String title;
  final String text;
  final double width;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: oh.headline(26).copyWith(height: 1.15),
              ),
            ),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: oh.lead.copyWith(height: 1.5)),
          ],
        ),
      ),
    );
  }
}

/// A small pill under the list: a way to start without typing a destination.
class _Shortcut extends StatelessWidget {
  const _Shortcut(this.icon, this.label, {required this.onTap});

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      child: Press(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(color: oh.raised, borderRadius: BorderRadius.circular(24)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OhIcon(icon, size: 20, color: oh.text2),
              const SizedBox(width: 8),
              Flexible(child: Text(label, style: oh.label.copyWith(fontSize: 15, height: 1.3))),
            ],
          ),
        ),
      ),
    );
  }
}
