/// Bottom sheets: [showOhSheet] and the [OhSheet] inside one.
library;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Opens a bottom sheet in the design's style: surface colour, 28 radius, a grabber.
Future<T?> showOhSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool scrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: scrollControlled,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    builder: (context) => OhSheet(child: builder(context)),
  );
}

/// The inside of a sheet: grabber, padding, room for the keyboard.
class OhSheet extends StatelessWidget {
  const OhSheet({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 12, 24, 28 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: oh.line, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 14),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
