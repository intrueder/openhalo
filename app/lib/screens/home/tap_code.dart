import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../app_scope.dart';
import '../../halo_controller.dart';
import '../../ui/halo.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import 'home_parts.dart';

/// Taps in an alarm code. The firmware accepts nothing else.
const tapCodeLength = 5;

/// A press at least this long on the phone's pad counts as a long tap.
const longTap = Duration(milliseconds: 350);

String _words(String code) {
  final words = [
    for (final c in code.toUpperCase().split('')) c == 'L' ? 'long' : 'short',
  ].join(', ');
  return words.isEmpty ? words : words[0].toUpperCase() + words.substring(1);
}

/// Chooses the alarm's tap code, either on a pad on the phone or by tapping the device itself.
class TapCodeScreen extends StatefulWidget {
  const TapCodeScreen({super.key, this.arm = false});

  /// Arm the alarm when the code is saved: the user came here by switching the alarm on.
  final bool arm;

  @override
  State<TapCodeScreen> createState() => _TapCodeScreenState();
}

class _TapCodeScreenState extends State<TapCodeScreen> {
  final _taps = <bool>[];
  bool _onDevice = false;
  bool _pressed = false;
  bool _saving = false;
  Duration _downAt = Duration.zero;
  HaloController? _halo;
  StreamSubscription<TapEvent>? _deviceTaps;
  Timer? _flash;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final halo = AppScope.of(context).halo;
    if (identical(halo, _halo)) return;
    unawaited(_deviceTaps?.cancel());
    _halo = halo;
    _deviceTaps = halo.taps.listen(_onDeviceTap);
  }

  @override
  void dispose() {
    // Shortcuts work again once nobody listens.
    _halo?.captureTaps = false;
    unawaited(_deviceTaps?.cancel());
    _flash?.cancel();
    super.dispose();
  }

  void _setSource(bool onDevice) {
    _flash?.cancel();
    _halo?.captureTaps = onDevice;
    setState(() {
      _onDevice = onDevice;
      _pressed = false;
    });
  }

  void _add(bool long) {
    if (_taps.length >= tapCodeLength) return;
    unawaited(long ? HapticFeedback.mediumImpact() : HapticFeedback.lightImpact());
    _taps.add(long);
  }

  void _onDeviceTap(TapEvent event) {
    if (!_onDevice || !mounted) return;
    setState(() {
      event.taps.forEach(_add);
      _pressed = true;
    });
    // The ring echoes the tap for about as long as it lasted.
    _flash?.cancel();
    _flash = Timer(Duration(milliseconds: event.taps.last ? 320 : 140), () {
      if (mounted) setState(() => _pressed = false);
    });
  }

  void _padDown(PointerDownEvent event) {
    if (_taps.length >= tapCodeLength) return;
    _downAt = event.timeStamp;
    setState(() => _pressed = true);
  }

  void _padUp(PointerEvent event) {
    if (!_pressed) return;
    setState(() {
      _pressed = false;
      if (event is PointerUpEvent) _add(event.timeStamp - _downAt >= longTap);
    });
  }

  Future<void> _save() async {
    final halo = _halo!;
    final code = _taps.map((long) => long ? 'L' : 'S').join();
    setState(() => _saving = true);
    await attempt(
      () => halo.setAlarm(armed: widget.arm || (halo.saved?.alarmArmed ?? false), tapCode: code),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (halo.saved?.tapCode == code && halo.error == null) {
      await Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute<void>(builder: (_) => const TapSavedScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final halo = AppScope.of(context).halo;
    final size = 260 * screenScale(context);
    final count = _taps.length;
    final full = count == tapCodeLength;
    final pattern = _taps.map((long) => long ? 'l' : 's').join();
    return OhPage(
      scroll: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OhBar(title: 'Alarm'),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(
              _onDevice ? 'Tap it on the device' : 'Tap your code',
              style: oh.headline(30),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _onDevice ? 'Tap your code on top of the halo.' : 'Five taps, each short or long.',
            style: oh.lead,
          ),
          const SizedBox(height: 20),
          OhSegments<bool>(
            options: const {false: 'On the phone', true: 'On the device'},
            value: _onDevice,
            onChanged: _setSource,
          ),
          const SizedBox(height: 28),
          Center(
            child: HaloSlot(
              size: size,
              scene: HaloScene.listening(pressed: _pressed),
              child: _onDevice
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [Text('Listening', style: oh.heading)],
                    )
                  : _Pad(
                      size: size * 184 / 260,
                      pressed: _pressed,
                      onDown: _padDown,
                      onUp: _padUp,
                      onShort: () => setState(() => _add(false)),
                      onLong: () => setState(() => _add(true)),
                    ),
            ),
          ),
          const SizedBox(height: 28),
          Center(child: TapMarks(pattern, slots: tapCodeLength, height: 16)),
          const SizedBox(height: 12),
          Text.rich(
            TextSpan(
              style: oh.small.copyWith(fontSize: 14),
              children: [
                TextSpan(
                  text: '$count of $tapCodeLength',
                  style: oh.num(16).copyWith(height: 1.1, letterSpacing: 0),
                ),
                TextSpan(text: full ? ' · that is your code' : ' · ${tapCodeLength - count} more'),
              ],
            ),
            textAlign: TextAlign.center,
          ),
          if (halo.error != null && !_saving) ...[
            const SizedBox(height: 12),
            FinePrint(halo.error!, center: true, color: oh.stop),
          ],
          const SizedBox(height: 24),
          const Spacer(),
          ButtonPair(
            OhButton(
              'Start over',
              kind: OhButtonKind.secondary,
              height: 64,
              onTap: () => setState(_taps.clear),
            ),
            OhButton('Save code', height: 64, onTap: full && !_saving ? _save : null),
          ),
        ],
      ),
    );
  }
}

/// The round pad inside the ring. A touch is timed from finger down to finger up.
class _Pad extends StatelessWidget {
  const _Pad({
    required this.size,
    required this.pressed,
    required this.onDown,
    required this.onUp,
    required this.onShort,
    required this.onLong,
  });

  final double size;
  final bool pressed;
  final ValueChanged<PointerDownEvent> onDown;
  final ValueChanged<PointerEvent> onUp;
  final VoidCallback onShort;
  final VoidCallback onLong;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      label: 'Tap pad',
      hint: 'Tap for a short tap, long press for a long one',
      onTap: onShort,
      onLongPress: onLong,
      excludeSemantics: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: onDown,
        onPointerUp: onUp,
        onPointerCancel: onUp,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: pressed ? oh.ledOff : oh.surface,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Tap here', style: oh.heading),
              const SizedBox(height: 6),
              Text('or hold', style: oh.small, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows the saved tap code and plays its rhythm on the ring.
class TapSavedScreen extends StatefulWidget {
  const TapSavedScreen({super.key});

  @override
  State<TapSavedScreen> createState() => _TapSavedScreenState();
}

class _TapSavedScreenState extends State<TapSavedScreen> {
  /// The tap being played, or null when nothing plays.
  int? _playing;
  bool _lit = false;
  int _run = 0;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // With reduced motion the rhythm plays only when asked for.
    if (!MediaQuery.disableAnimationsOf(context)) unawaited(_play());
  }

  @override
  void dispose() {
    _run++;
    super.dispose();
  }

  Future<void> _play() async {
    final code = AppScope.of(context).halo.saved?.tapCode ?? '';
    final run = ++_run;
    bool stopped() => !mounted || run != _run;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    for (var i = 0; i < code.length; i++) {
      if (stopped()) return;
      final long = code[i].toUpperCase() == 'L';
      unawaited(long ? HapticFeedback.mediumImpact() : HapticFeedback.lightImpact());
      setState(() {
        _playing = i;
        _lit = true;
      });
      await Future<void>.delayed(Duration(milliseconds: long ? 480 : 140));
      if (stopped()) return;
      setState(() => _lit = false);
      await Future<void>.delayed(const Duration(milliseconds: 260));
    }
    if (stopped()) return;
    setState(() => _playing = null);
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final halo = AppScope.of(context).halo;
    final size = 260 * screenScale(context);
    return ListenableBuilder(
      listenable: halo,
      builder: (context, _) {
        final code = halo.saved?.tapCode ?? '';
        final playing = _playing;
        return OhPage(
          scroll: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const OhBar(title: 'Alarm'),
              const SizedBox(height: 20),
              Center(
                child: HaloSlot(
                  size: size,
                  scene: HaloScene.listening(pressed: _lit),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (playing == null)
                        TapMarks(code, height: 14)
                      else
                        TapMarks(code.substring(0, playing + 1), slots: code.length, height: 14),
                      const SizedBox(height: 12),
                      Text(
                        playing == null
                            ? 'Your tap code'
                            : 'Playing · tap ${playing + 1} of ${code.length}',
                        style: oh.small,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Semantics(header: true, child: Text(_words(code), style: oh.headline(24))),
              const SizedBox(height: 10),
              Text('Tap this on the device to disarm it.', style: oh.lead),
              const SizedBox(height: 24),
              ButtonPair(
                OhButton('Play it again', kind: OhButtonKind.secondary, onTap: _play),
                OhButton(
                  'Change code',
                  kind: OhButtonKind.secondary,
                  onTap: () => Navigator.of(
                    context,
                  ).pushReplacement(MaterialPageRoute<void>(builder: (_) => const TapCodeScreen())),
                ),
              ),
              const Spacer(),
            ],
          ),
        );
      },
    );
  }
}
