import 'package:flutter/material.dart';

import '../../../../core/design_system.dart';
import '../../../../core/theme/tokens.dart';
import '../../widgets/flow_page.dart';

/// For someone who still has the password, from another phone or another app.
class PasswordStep extends StatefulWidget {
  const PasswordStep({super.key, required this.onSubmit, required this.onBack, this.alert});

  /// Gets the password without the spaces a person types to keep their place.
  final ValueChanged<String> onSubmit;
  final VoidCallback onBack;
  final Widget? alert;

  @override
  State<PasswordStep> createState() => _PasswordStepState();
}

class _PasswordStepState extends State<PasswordStep> {
  final _controller = TextEditingController();

  String get _password => _controller.text.replaceAll(RegExp(r'\s'), '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_password.isEmpty) return;
    FocusScope.of(context).unfocus();
    widget.onSubmit(_password);
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return FlowPage(
      alert: widget.alert,
      actions: [
        OhButton('Pair with this password', height: 64, onTap: _password.isEmpty ? null : _submit),
        const SizedBox(height: 6),
        OhButton("I don't have it", kind: OhButtonKind.quiet, onTap: widget.onBack),
      ],
      children: [
        OhBar(title: 'Device password', onBack: widget.onBack),
        const FlowWords(
          'Coming from another phone?',
          'Type the password shown there. Your halo then pairs with this phone as it is, with no reset and nothing '
              'erased.',
          top: 16,
          size: 30,
          gap: 10,
        ),
        const SizedBox(height: 28),
        Text('Password', style: oh.label.copyWith(color: oh.text2)),
        const SizedBox(height: 10),
        Semantics(
          label: 'Password',
          child: Container(
            constraints: const BoxConstraints(minHeight: 72),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 26),
            decoration: BoxDecoration(
              color: oh.raised,
              borderRadius: BorderRadius.circular(36),
              border: Border.all(color: oh.beam, width: 2),
            ),
            child: TextField(
              controller: _controller,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.visiblePassword,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
              style: oh.label.copyWith(fontSize: 26, height: 1.2, letterSpacing: 0.08 * 26),
              cursorColor: oh.text,
              decoration: const InputDecoration(border: InputBorder.none),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text("Capitals matter; spaces don't. Paste works too.", style: oh.fine),
      ],
    );
  }
}
