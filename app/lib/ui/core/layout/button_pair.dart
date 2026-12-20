/// Two buttons side by side.
library;

import 'package:flutter/material.dart';

/// Two buttons side by side, as at the bottom of several screens.
class ButtonPair extends StatelessWidget {
  const ButtonPair(this.left, this.right, {super.key});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      const SizedBox(width: 8),
      Expanded(child: right),
    ],
  );
}
