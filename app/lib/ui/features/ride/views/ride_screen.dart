import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../alerts/alerts_controller.dart';
import '../../../../app/app_scope.dart';
import '../../../../core/settings.dart';
import '../../../../halo/halo_connection.dart' show HaloPhase;
import '../../../../halo/halo_controller.dart';
import '../../../../nav/nav_controller.dart';
import '../../../../nav/nav_phase.dart';
import '../../../../nav/ride_cues.dart';
import '../../../../nav/ride_mode.dart';
import 'ride_summary_screen.dart';
import 'ride_view.dart';

/// The ride under way, whatever state it is in, then its summary. Leaving ends the ride and
/// goes back to Home.
class RideScreen extends StatefulWidget {
  const RideScreen({super.key, this.share = shareRide});

  /// Hands the summary to another app; replaced in tests.
  final RideSharer share;

  @override
  State<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends State<RideScreen> {
  late NavController _nav;
  late HaloController _halo;
  late AppSettings _settings;
  AlertsController? _alerts;
  Listenable? _all;

  /// A ride was on this screen: when the controller has none any more, the screen is done.
  bool _rode = false;
  bool _left = false;
  RideMode? _mode;

  final _cues = RideCues();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.of(context);
    _nav = scope.nav!; // The ride is the controller's.
    _halo = scope.halo;
    _settings = scope.settings;
    _alerts = scope.alerts;
    final all = Listenable.merge([_nav, _halo, _settings, _alerts, _cues]);
    _all?.removeListener(_onChange);
    _all = all..addListener(_onChange);
    _follow();
  }

  @override
  void dispose() {
    _all?.removeListener(_onChange);
    _cues.dispose();
    super.dispose();
  }

  bool get _riding => _nav.phase == NavPhase.riding || _nav.phase == NavPhase.arrived;

  void _onChange() {
    _follow();
    if (mounted) setState(() {});
  }

  /// Takes in the state of the ride: whether to leave, and what the rider should feel.
  void _follow() {
    final phase = _nav.phase;
    if (_riding || phase == NavPhase.summary) {
      _rode = true;
    } else if (_rode) {
      // Ended with nothing to sum up, or the summary was closed.
      WidgetsBinding.instance.addPostFrameCallback((_) => _leave());
    }
    _mode = _riding ? rideModeOf(_nav) : null;
    _cues.follow(
      _nav,
      _mode,
      rain: _nav.phase == NavPhase.riding && _alerts?.rain != null,
      turnVibration: _settings.turnVibration,
    );
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  /// Ends the ride. The summary follows, or Home when the ride was too short for one.
  void _end() {
    if (_riding) {
      unawaited(_nav.stop());
    } else {
      _leave();
    }
  }

  void _closeSummary() {
    _nav.clear();
    _leave();
  }

  @override
  Widget build(BuildContext context) {
    final summary = _nav.summary;
    final showSummary = _nav.phase == NavPhase.summary && summary != null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) showSummary ? _closeSummary() : _end();
      },
      child: showSummary
          ? RideSummaryScreen(
              ride: summary,
              onDone: _closeSummary,
              share: widget.share,
              notice: _nav.error,
              reveal: true,
            )
          : RideView(
              nav: _nav,
              mode: _mode,
              metric: _settings.metric,
              haloReady: _halo.phase == HaloPhase.ready,
              haloLost:
                  _halo.phase == HaloPhase.disconnected || _halo.phase == HaloPhase.connecting,
              rain: _nav.phase == NavPhase.riding ? _alerts?.rain : null,
              rainOnRing: _cues.rainOnRing,
              onEnd: _end,
            ),
    );
  }
}
