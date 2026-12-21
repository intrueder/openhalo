import 'package:flutter/material.dart';
import 'package:sh2_core/sh2_core.dart';

import '../../../../app/app_scope.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/halo/halo_widgets.dart';
import '../../../core/theme/tokens.dart';

/// Sends a short text to the device's display.
class HomeTextScreen extends StatefulWidget {
  const HomeTextScreen({super.key});

  /// What fits on the display in one go.
  static const maxLength = 18;

  /// Drops what the display cannot draw: anything outside Western European letters, digits and
  /// punctuation.
  static String clean(String text) {
    final kept = text.runes.where((r) => (r >= 0x20 && r <= 0x7e) || (r >= 0xa1 && r <= 0xff));
    return String.fromCharCodes(kept.take(maxLength));
  }

  @override
  State<HomeTextScreen> createState() => _HomeTextScreenState();
}

class _HomeTextScreenState extends State<HomeTextScreen> {
  static const _presets = ['On my way', 'Back in 5 min', 'Hello'];

  final _text = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _set(String text) {
    final cleaned = HomeTextScreen.clean(text);
    if (cleaned != _text.text) {
      _text.value = TextEditingValue(
        text: cleaned,
        selection: TextSelection.collapsed(offset: cleaned.length),
      );
    }
    setState(() => _error = null);
  }

  Future<void> _send() async {
    final halo = AppScope.of(context).halo;
    setState(() => _sending = true);
    await halo.attempt(() => halo.showMessage(_text.text.trim(), NotificationIcon.message));
    if (!mounted) return;
    if (halo.error == null) {
      await Navigator.of(context).maybePop();
    } else {
      setState(() {
        _sending = false;
        _error = halo.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final size = 320 * screenScale(context);
    final text = _text.text;
    return OhPage(
      scroll: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(header: true, child: Text('Show a text', style: oh.heading)),
                ),
                OhIconButton(
                  OhIcons.close,
                  label: 'Close',
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: HaloSlot(
              size: size,
              // The pulse of lights at the top that a notification makes on the device.
              scene: const HaloScene(HaloKind.arc, span: 5),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: oh.line),
                ),
                child: OledPreview(
                  width: size * 0.7,
                  lines: [if (text.trim().isNotEmpty) text.trim()],
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: Text('Text', style: oh.label.copyWith(color: oh.text2)),
              ),
              Text(
                '${text.length} of ${HomeTextScreen.maxLength}',
                style: oh.num(
                  16,
                  weight: 500,
                  color: oh.text2,
                ).copyWith(height: 1.1, letterSpacing: 0),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OhField(
            controller: _text,
            hint: 'Back in 5 min',
            maxLength: HomeTextScreen.maxLength,
            onChanged: _set,
            onSubmitted: (_) => text.trim().isEmpty ? null : _send(),
          ),
          const SizedBox(height: 10),
          const FinePrint('Latin letters, digits and punctuation only.'),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in _presets)
                OhPanel(
                  radius: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  onTap: () => _set(preset),
                  child: Text(preset, style: oh.body.copyWith(fontSize: 15)),
                ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            FinePrint(_error!, center: true, color: oh.stop),
          ],
          const SizedBox(height: 24),
          const Spacer(),
          OhButton(
            'Show on the device',
            height: 64,
            onTap: text.trim().isEmpty || _sending ? null : _send,
          ),
        ],
      ),
    );
  }
}
