/// The scale factor for sizes on narrow phones.
library;

import 'package:flutter/widgets.dart';

import '../../tokens.dart';

/// How far sizes shrink on a phone narrower than [Breakpoints.designWidth].
double screenScale(BuildContext context) =>
    (MediaQuery.sizeOf(context).width / Breakpoints.designWidth).clamp(0.7, 1.0);
