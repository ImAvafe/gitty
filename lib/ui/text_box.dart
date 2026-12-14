/// Figma "TextBox": a box to write Markdown in, the card's background and a
/// gray border that lightens while it has focus, the field over a row of
/// buttons. The issue modal's description and comments use it, and
/// [MarkdownView] shows Markdown, read-only, as it will look on GitHub.
///
/// The box edits the Markdown source itself (GitHub's own editor does the
/// same), so saving never changes what the user didn't touch: tables, HTML
/// and issue templates' `<!-- -->` comments included.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:mix/mix.dart';

import '../github/native.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';

/// The box without its field: `px-3 py-2.5`, `rounded-lg`, the card's
/// background and the input's border (`focused`: input-focus's).
BoxStyler textBoxFrame({bool focused = false}) => BoxStyler()
    .padding(.symmetric(horizontal: TwSpacing.s3(), vertical: TwSpacing.s2_5()))
    .borderRadius(.all(TwRadius.lg()))
    .border(.all(.color(focused ? GD.inputFocus() : GD.input())))
    .color(GD.card());

/// A text box editing `controller`'s Markdown, showing `hint` while empty,
/// with `buttons` at its bottom right while `showButtons`; at least
/// `minHeight` tall.
class TextBox extends StatefulWidget {
  const TextBox({
    super.key,
    required this.controller,
    required this.hint,
    this.buttons = const [],
    this.showButtons = true,
    this.minHeight = 44,
    this.autofocus = false,
    this.onEscape,
  });

  final TextEditingController controller;
  final String hint;
  final List<Widget> buttons;
  final bool showButtons;
  final double minHeight;
  final bool autofocus;
  final VoidCallback? onEscape;

  @override
  State<TextBox> createState() => _TextBoxState();
}

class _TextBoxState extends State<TextBox> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    // A press anywhere in the box puts the caret in its field.
    onTap: _focus.requestFocus,
    child: Box(
      style: textBoxFrame(focused: _focus.hasFocus),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          ConstrainedBox(
            // Less the box's `py-2.5` and border.
            constraints: BoxConstraints(minHeight: widget.minHeight - 22),
            child: GitTextField(
              controller: widget.controller,
              focusNode: _focus,
              hint: widget.hint,
              autofocus: widget.autofocus,
              maxLines: null,
              onEscape: widget.onEscape,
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

/// Markdown, drawn read-only in the app's text (`text-base`), its headings
/// a step up the scale each, code in mono on `muted`; its links open in the
/// browser.
class MarkdownView extends StatelessWidget {
  const MarkdownView(this.source, {super.key});

  final String source;

  /// HTML comments (issue templates' notes) show nothing on GitHub.
  static final _comments = RegExp(r'<!--[\s\S]*?-->');

  @override
  Widget build(BuildContext context) {
    final foreground = GD.foreground.resolve(context);
    final muted = GD.mutedForeground.resolve(context);
    final code = GD.muted.resolve(context);
    final border = GD.border.resolve(context);
    TextStyle style(double size, double line, [FontWeight? weight]) =>
        TextStyle(
          fontFamily: fontSans,
          fontSize: size,
          height: line / size,
          fontWeight: weight,
          color: foreground,
        );
    final body = style(16, 24);
    return MarkdownBody(
      data: source.replaceAll(_comments, '').trim(),
      onTapLink: (_, href, _) {
        if (href != null) openUrl(href);
      },
      styleSheet: MarkdownStyleSheet(
        p: body,
        a: body.copyWith(decoration: TextDecoration.underline),
        h1: style(20, 28, semibold),
        h2: style(18, 28, semibold),
        h3: style(16, 24, semibold),
        h4: style(16, 24, semibold),
        h5: style(16, 24, semibold),
        h6: style(16, 24, semibold),
        h1Padding: const EdgeInsets.only(top: 8),
        h2Padding: const EdgeInsets.only(top: 8),
        h3Padding: const EdgeInsets.only(top: 8),
        em: const TextStyle(fontStyle: FontStyle.italic),
        strong: const TextStyle(fontWeight: semibold),
        del: const TextStyle(decoration: TextDecoration.lineThrough),
        code: body.copyWith(
          fontFamily: fontMono,
          fontSize: 12,
          backgroundColor: code,
        ),
        codeblockPadding: const EdgeInsets.all(12),
        codeblockDecoration: BoxDecoration(
          color: code,
          borderRadius: BorderRadius.circular(6),
        ),
        blockquote: body.copyWith(color: muted),
        blockquotePadding: const EdgeInsets.only(left: 12),
        blockquoteDecoration: BoxDecoration(
          border: Border(left: BorderSide(color: border, width: 2)),
        ),
        listBullet: body.copyWith(color: muted),
        listIndent: 24,
        blockSpacing: 8,
        horizontalRuleDecoration: BoxDecoration(
          border: Border(top: BorderSide(color: border)),
        ),
        tableHead: style(16, 24, semibold),
        tableBody: body,
        tableBorder: TableBorder.all(color: border),
        tableCellsPadding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 4,
        ),
        checkbox: body.copyWith(color: muted),
      ),
    );
  }
}
