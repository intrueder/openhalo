/// The text field.
library;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// A text field in the design's style: a raised pill.
class OhField extends StatelessWidget {
  const OhField({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    this.maxLength,
    this.onSubmitted,
    this.onChanged,
    this.autofocus = false,
    this.leading,
    this.obscure = false,
    this.action = TextInputAction.done,
  });

  final TextEditingController controller;
  final String? label;
  final String? hint;
  final int? maxLength;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final Widget? leading;
  final bool obscure;
  final TextInputAction action;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(color: oh.raised, borderRadius: BorderRadius.circular(Radii.field)),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Semantics(
              label: label,
              child: TextField(
                controller: controller,
                autofocus: autofocus,
                maxLength: maxLength,
                obscureText: obscure,
                textInputAction: action,
                onSubmitted: onSubmitted,
                onChanged: onChanged,
                style: oh.body.copyWith(fontSize: 18),
                cursorColor: oh.text,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  counterText: '',
                  hintText: hint,
                  hintStyle: oh.body.copyWith(fontSize: 18, color: oh.text3),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
