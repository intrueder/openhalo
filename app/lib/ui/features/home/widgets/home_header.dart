/// The top of Home.
library;

import 'package:flutter/material.dart';

import '../../../core/design_system.dart';
import '../../../core/theme/tokens.dart';

/// The top of Home: the device's name, a status line, and the way into Settings.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.name,
    required this.status,
    required this.dot,
    this.glow = true,
    this.onSettings,
  });

  final String name;
  final String status;
  final Color dot;
  final bool glow;

  /// Opens Settings. Without it the header has no Settings button; Home, its only user, always
  /// passes one.
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    name,
                    style: oh.heading,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    OhDot(color: dot, glow: glow),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        status,
                        style: oh.small,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (onSettings != null)
            OhIconButton(OhIcons.settings, label: 'Settings', onTap: onSettings),
        ],
      ),
    );
  }
}
