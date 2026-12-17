/// Figma "TextBox": a box to write Markdown in, its source highlighted
/// ([MarkdownEditor]). The card's background, a gray border that lightens
/// while it has focus, the editor over a row of buttons. The issue modal's
/// description and comments use it.
library;

import 'package:code_forge/code_forge.dart';
import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';

import '../theme/gitdash_theme.dart';
import 'markdown.dart';

/// The box without its editor: `px-3 py-2.5`, `rounded-lg`, the card's
/// background and the input's border (`focused`: input-focus's).
BoxStyler textBoxFrame({bool focused = false}) => BoxStyler()
    .padding(.symmetric(horizontal: TwSpacing.s3(), vertical: TwSpacing.s2_5()))
    .borderRadius(.all(TwRadius.lg()))
    .border(.all(.color(focused ? GD.inputFocus() : GD.input())))
    .color(GD.card());

/// A text box editing `controller`'s Markdown, showing `hint` while empty,
/// with `buttons` at its bottom right while `showButtons`; at least
/// `minHeight` tall. `onChanged` runs after each edit; Shift-Return runs
/// `onSubmit` (its main button's action), as Return makes a new line. A
/// click outside the box, its buttons included, lets go of the focus.
class TextBox extends StatefulWidget {
  const TextBox({
    super.key,
    required this.controller,
    required this.hint,
    this.buttons = const [],
    this.showButtons = true,
    this.minHeight = 44,
    this.autofocus = false,
    this.onChanged,
    this.onSubmit,
  });

  final CodeForgeController controller;
  final String hint;
  final List<Widget> buttons;
  final bool showButtons;
  final double minHeight;
  final bool autofocus;
  final VoidCallback? onChanged;
  final VoidCallback? onSubmit;

  @override
  State<TextBox> createState() => _TextBoxState();
}

class _TextBoxState extends State<TextBox> {
  final _focus = FocusNode();
  late String _text = widget.controller.text;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(TextBox old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _text = widget.controller.text;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  /// Edits, not caret moves, run `onChanged`.
  void _changed() {
    final text = widget.controller.text;
    if (text == _text) return;
    _text = text;
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => TapRegion(
    onTapOutside: (_) {
      if (_focus.hasFocus) _focus.unfocus();
    },
    child: Box(
      style: textBoxFrame(focused: _focus.hasFocus),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          GestureDetector(
            // A press below the text puts the caret at its end.
            behavior: HitTestBehavior.translucent,
            onTap: () {
              if (_focus.hasFocus) return;
              final controller = widget.controller;
              controller.selection = TextSelection.collapsed(
                offset: controller.text.length,
              );
              _focus.requestFocus();
            },
            child: MarkdownEditor(
              widget.controller,
              compact: true,
              hint: widget.hint,
              autofocus: widget.autofocus,
              focusNode: _focus,
              onSubmit: widget.onSubmit,
              // Less the box's `py-2.5` and border.
              minHeight: widget.minHeight - 22,
            ),
          ),
          if (widget.showButtons && widget.buttons.isNotEmpty)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: 8,
              children: widget.buttons,
            ),
        ],
      ),
    ),
  );
}
