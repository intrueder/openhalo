/// The icons and type sizes shared by the alert screens.
library;

import 'package:flutter/widgets.dart';

import '../../../core/theme/tokens.dart';

/// A handset and a speech bubble; `OhIcons` has neither in this shape.
abstract final class AlertIcons {
  static const phone =
      '<path d="M6 3h3l2 5-2.500 1.500a11 11 0 005 5L15 12l5 2v3a3 3 0 01-3 3A14 14 0 013 6a3 3 0 013-3z"/>';
  static const message = '<path d="M4 5h16v11H9l-5 4z"/>';
}

/// The type sizes of the alert screens that the shared styles do not name.
extension AlertsType on Oh {
  /// The typeface is a variable font: the axis has to follow the weight.
  TextStyle _semibold(TextStyle style) => style.copyWith(
    fontWeight: FontWeight.w600,
    fontVariations: const [FontVariation('wght', 600)],
  );

  TextStyle get rowStrong => _semibold(rowTitle);
  TextStyle get rowDetail => small.copyWith(height: 1.35);
  TextStyle get cardText => body.copyWith(fontSize: 14, height: 1.45, color: soft);
}
