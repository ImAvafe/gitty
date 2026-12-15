/// What the modals share: a layer over the window that closes on a press
/// beside the panel or on Escape, with the panel at the window's top
/// center.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';

import '../theme/gitdash_theme.dart';

class ModalFrame extends StatelessWidget {
  const ModalFrame({
    super.key,
    required this.onClose,
    required this.width,
    required this.child,
    this.top = 96,
    this.bottom = 0,
    this.backdrop = true,
    this.border = false,
  });

  final VoidCallback onClose;
  final double width;
  final Widget child;

  /// From the window's top to the panel's.
  final double top;

  /// Room the panel leaves at the window's bottom (it is as tall as its
  /// content, up to there).
  final double bottom;

  /// Dims the window behind it.
  final bool backdrop;

  /// A border around the panel.
  final bool border;

  @override
  Widget build(BuildContext context) {
    var panel = BoxStyler()
        .width(width)
        .borderRadius(.all(TwRadius.xl()))
        .clipBehavior(Clip.antiAlias)
        .color(GD.popover())
        .decoration(shadowLg);
    if (border) panel = panel.border(.all(.color(GD.border())));
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
      child: FocusScope(
        autofocus: true,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClose,
                child: backdrop
                    ? Box(style: BoxStyler().color(GD.backdrop()))
                    : null,
              ),
            ),
            Positioned.fill(
              top: top,
              bottom: bottom,
              child: Align(
                alignment: Alignment.topCenter,
                // Keeps presses inside from reaching the backdrop.
                child: GestureDetector(
                  onTap: () {},
                  child: Box(style: panel, child: child),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
