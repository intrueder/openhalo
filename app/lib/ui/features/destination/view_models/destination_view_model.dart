import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../nav/data/recents.dart';
import '../../../../nav/models/place.dart';
import '../../../../nav/nav_controller.dart';
import '../../../../nav/nav_phase.dart';

/// The state of "Where to?": what was typed, which search the results belong to, and whether
/// the route preview is open. It follows the [NavController] and the [Recents], waits for a
/// pause in typing before it searches, and asks the screen to show the preview when routes
/// arrive.
class DestinationViewModel extends ChangeNotifier {
  DestinationViewModel({
    required this.nav,
    this.recents,
    this.debounce = const Duration(milliseconds: 600),
  }) {
    nav.addListener(_onNav);
    recents?.addListener(notifyListeners);
  }

  final NavController nav;

  /// The last destinations; without them the list starts empty and nothing can be forgotten.
  final Recents? recents;

  /// How long the rider pauses in typing before the search starts by itself.
  final Duration debounce;

  /// Shows the route preview and completes when it closes. It returns null when the screen
  /// cannot show it now: it is not in front, or it is gone.
  Future<void>? Function()? showPreview;

  Timer? _typing;
  String _text = '';

  /// The words of the latest search; the results belong to them.
  String _searched = '';
  bool _previewOpen = false;

  /// The route preview is open.
  bool get previewOpen => _previewOpen;

  bool get offline => nav.phase == NavPhase.offline;
  bool get working => nav.phase == NavPhase.working;

  /// The list shows search results rather than the recent places.
  bool get searched => _text.trim().isNotEmpty && _searched.isNotEmpty;

  /// The results of the search, or the recent places.
  List<Place> get places => searched ? nav.results : (recents?.places ?? const <Place>[]);

  /// A place was chosen and its routes are being worked out.
  bool get routing => working && nav.destination != null;

  /// The heading over the list.
  String get heading {
    if (routing) return 'Working out the route';
    if (!searched) return 'Recent';
    if (working) return 'Searching';
    final count = places.length;
    return count == 1 ? '1 place' : '$count places';
  }

  /// With an empty list: a search or a request found nothing, rather than there being no
  /// recent places yet.
  bool get nothingFound => searched || nav.error != null;

  /// The text in the search field changed. The search service is a shared, free one: it is
  /// asked once the rider pauses, not for each letter, and only for three letters or more.
  void queryChanged(String text) {
    _typing?.cancel();
    _text = text;
    notifyListeners();
    if (text.trim().length >= 3) {
      _typing = Timer(debounce, () => search(text));
    }
  }

  /// Searches for [text] now.
  void search(String text) {
    _typing?.cancel();
    final words = text.trim();
    if (words.isEmpty) return;
    _searched = words;
    unawaited(nav.search(words));
  }

  /// The search field was cleared: back to the recent places.
  void clear() {
    _typing?.cancel();
    _text = '';
    _searched = '';
    nav.clear();
    notifyListeners();
  }

  /// The screen is left: the search ends, so that nothing keeps retrying behind Home.
  void leave() => nav.clear();

  /// Removes [place] from the recent places.
  Future<void> forget(Place place) async {
    await recents?.remove(place);
  }

  /// Opens the preview when routes arrive and it is not open yet: after a tap on a place, or
  /// when a route that failed offline gets through by itself.
  void _onNav() {
    if (!_previewOpen && nav.phase == NavPhase.preview) {
      final shown = showPreview?.call();
      if (shown != null) unawaited(_whileOpen(shown));
    }
    notifyListeners();
  }

  Future<void> _whileOpen(Future<void> shown) async {
    _previewOpen = true;
    try {
      await shown;
    } finally {
      _previewOpen = false;
    }
  }

  @override
  void dispose() {
    _typing?.cancel();
    nav.removeListener(_onNav);
    recents?.removeListener(notifyListeners);
    super.dispose();
  }
}
