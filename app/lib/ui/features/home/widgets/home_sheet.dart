import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../../app/app_scope.dart';
import '../../../core/design_system.dart';
import '../../../core/halo/halo_face.dart';
import '../../../core/halo/halo_numeral.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/halo/halo_widgets.dart';
import '../../../core/theme/tokens.dart';

/// Opens a sheet of Home. Unlike a plain sheet it covers the whole screen, so that it can hold a
/// halo above the panel. That halo stays put and fades in while the panel rises.
Future<void> showHomeSheet(BuildContext context, {required WidgetBuilder builder}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    builder: builder,
  );
}

/// The layout of a sheet of Home: the halo at 240 above, the panel with [children] below.
class HomeSheetFrame extends StatelessWidget {
  const HomeSheetFrame({super.key, required this.scene, required this.children});

  final HaloScene scene;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final halo = AppScope.of(context).halo;
    final media = MediaQuery.of(context);
    final size = 240 * screenScale(context);
    // The halo sits 88 from the top of the page, below the status bar.
    final top = media.padding.top + 88;
    final battery = halo.state?.batteryPercent;
    final route = ModalRoute.of(context)?.animation;
    Widget above = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).maybePop(),
      // Clips instead of overflowing when a small screen leaves less room than the halo needs.
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.only(top: top),
          child: Center(
            child: HaloSlot(
              size: size,
              scene: scene,
              child: HaloFace(
                size: size,
                child: HaloNumeral(
                  battery == null ? '–' : '$battery',
                  unit: battery == null ? null : '%',
                  size: 80 * size / 240,
                  caption: 'Battery',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (route != null) {
      above = _HeldInPlace(
        child: FadeTransition(opacity: route, child: above),
      );
    }
    return Column(
      children: [
        Expanded(child: above),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: math.max(media.size.height - top - size - 16, media.size.height * 0.5),
          ),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: oh.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.card)),
            ),
            padding: EdgeInsets.fromLTRB(24, 12, 24, 28 + media.padding.bottom),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: oh.line,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Paints its child where it will be once the sheet is fully open, while the sheet slides in or
/// is dragged away, so the halo does not ride up with the panel. A full-screen sheet is open
/// when its top is at the top of the screen.
class _HeldInPlace extends SingleChildRenderObjectWidget {
  const _HeldInPlace({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHeldInPlace();
}

class _RenderHeldInPlace extends RenderProxyBox {
  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    // This box sits at the top of the sheet, so its distance from the top of the screen is how
    // far the sheet still has to rise.
    final lag = math.max(0.0, localToGlobal(Offset.zero).dy);
    context.paintChild(child, offset.translate(0, -lag));
  }
}
