/// Signal strength as bars. Device-specific; moves to its feature later.
library;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Signal strength as four bars.
class SignalBars extends StatelessWidget {
  const SignalBars(this.rssi, {super.key});
  final int rssi;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final bars = rssi >= -60
        ? 4
        : rssi >= -72
        ? 3
        : rssi >= -84
        ? 2
        : 1;
    return Semantics(
      label: 'Signal: $bars of 4 bars',
      child: SizedBox(
        width: 28,
        height: 28,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(width: 3),
              Container(
                width: 4,
                height: 6.0 + 5 * i,
                margin: const EdgeInsets.only(bottom: 4),
                decoration: BoxDecoration(
                  color: i < bars ? oh.text : oh.line,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
