/// What the modals share: a layer over the window that closes on a press
/// beside the panel or on Escape, with the panel at the window's top
/// center.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';

import '../theme/gitdash_theme.dart';

class ModalFrame extends StatefulWidget {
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
  State<ModalFrame> createState() => _ModalFrameState();
}

class _ModalFrameState extends State<ModalFrame> {
  final _scope = FocusScopeNode(debugLabel: 'Modal');

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_keepFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_keepFocus);
    _scope.dispose();
    super.dispose();
  }

  /// When the focused control goes away (a chip's clear button, say),
  /// focus falls to the window's root, where Escape would pass the modal
  /// by: it comes back to the modal. Focus in a menu over it stays there.
  void _keepFocus() {
    final focus = FocusManager.instance.primaryFocus;
    if (!mounted || _scope.hasFocus) return;
    if (focus == null || focus == FocusManager.instance.rootScope) {
      _scope.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    var panel = BoxStyler()
        .width(widget.width)
        .borderRadius(.all(TwRadius.xl()))
        .clipBehavior(Clip.antiAlias)
        .color(GD.popover())
        .decoration(shadowLg);
    if (widget.border) panel = panel.border(.all(.color(GD.border())));
    // Selectable text (a SelectionArea) takes Escape itself and hands it
    // up as a DismissIntent, so that closes the modal too.
    return Actions(
      actions: {
        DismissIntent: CallbackAction<DismissIntent>(
          onInvoke: (_) {
            widget.onClose();
            return null;
          },
        ),
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
        },
        child: FocusScope(
          node: _scope,
          autofocus: true,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onClose,
                  child: widget.backdrop
                      ? Box(style: BoxStyler().color(GD.backdrop()))
                      : null,
                ),
              ),
              Positioned.fill(
                top: widget.top,
                bottom: widget.bottom,
                child: Align(
                  alignment: Alignment.topCenter,
                  // Keeps presses inside from reaching the backdrop.
                  child: GestureDetector(
                    onTap: () {},
                    child: Box(style: panel, child: widget.child),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
