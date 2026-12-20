import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../home/home_parts.dart';

/// The device's password: hidden until asked for, and copyable.
class PasswordScreen extends StatefulWidget {
  const PasswordScreen({super.key});

  /// The password hides again after this long.
  static const revealFor = Duration(seconds: 30);

  /// A copy stays on the clipboard this long.
  static const clipboardFor = Duration(minutes: 1);

  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> {
  bool _shown = false;
  bool _copied = false;
  Timer? _hide;

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _toggle() {
    _hide?.cancel();
    setState(() => _shown = !_shown);
    if (_shown) {
      _hide = Timer(PasswordScreen.revealFor, () {
        if (mounted) setState(() => _shown = false);
      });
    }
  }

  Future<void> _copy(String password) async {
    await Clipboard.setData(ClipboardData(text: password));
    if (mounted) setState(() => _copied = true);
    // Not tied to this screen: the promise holds after the user has left it.
    Timer(PasswordScreen.clipboardFor, () async {
      final now = await Clipboard.getData(Clipboard.kTextPlain);
      if (now?.text == password) await Clipboard.setData(const ClipboardData(text: ''));
    });
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final password = AppScope.of(context).halo.saved?.password ?? '';
    final groups = [
      for (var i = 0; i < password.length; i += 4)
        password.substring(i, (i + 4).clamp(0, password.length)),
    ];
    return OhPage(
      scroll: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OhBar(title: 'Device password'),
          const SizedBox(height: 16),
          Text(
            'This is what lets a phone talk to your halo. Keep it like a recovery key: with it, another phone '
            'or another app can connect without a reset.',
            style: oh.lead,
          ),
          const SizedBox(height: 24),
          OhPanel(
            radius: 38,
            padding: const EdgeInsets.fromLTRB(26, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: _shown
                      ? Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          children: [
                            for (final group in groups)
                              Text(
                                group,
                                style: oh.num(
                                  20,
                                  weight: 500,
                                ).copyWith(height: 1.1, letterSpacing: 0.6),
                              ),
                          ],
                        )
                      : Semantics(
                          label: 'Password hidden',
                          // Always sixteen dots: the mask does not give away the length.
                          child: Wrap(
                            spacing: 14,
                            runSpacing: 8,
                            children: [
                              for (var g = 0; g < 4; g++)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (var i = 0; i < 4; i++) ...[
                                      if (i > 0) const SizedBox(width: 5),
                                      OhDot(color: oh.text, size: 9, glow: false),
                                    ],
                                  ],
                                ),
                            ],
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Semantics(
                  button: true,
                  label: _shown ? 'Hide the password' : 'Show the password',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggle,
                    child: Container(
                      width: 52,
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: oh.surface),
                      child: OhIcon(OhIcons.eye, color: oh.text),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const FinePrint('Hides again after 30 seconds.'),
          const SizedBox(height: 20),
          ButtonPair(
            OhButton(
              _shown ? 'Hide' : 'Show',
              kind: OhButtonKind.secondary,
              icon: OhIcons.eye,
              onTap: _toggle,
            ),
            OhButton(
              _copied ? 'Copied' : 'Copy',
              kind: OhButtonKind.secondary,
              icon: OhIcons.copy,
              onTap: password.isEmpty ? null : () => _copy(password),
            ),
          ),
          const SizedBox(height: 10),
          const FinePrint('The clipboard is cleared after one minute.'),
          const SizedBox(height: 24),
          const Spacer(),
          const FinePrint("Stored only in this phone's secure storage.", center: true),
        ],
      ),
    );
  }
}
