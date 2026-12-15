/// Figma "TextBox": a box to write Markdown in, as formatted text
/// (appflowy_editor): headings, lists, code and links show as they will
/// once saved, while they are typed. The card's background, a gray border
/// that lightens while it has focus, the editor over a row of buttons. The
/// issue modal's description and comments use it, and [MarkdownView] shows
/// Markdown read-only.
library;

import 'dart:async';

import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:mix/mix.dart';

import '../github/native.dart';
import '../theme/gitdash_theme.dart';

/// An editor holding `source` (Markdown).
EditorState editorOf(String source) {
  final document = markdownToDocument(source.trim());
  if (document.root.children.isEmpty) {
    return EditorState(document: Document.blank(withInitialText: true));
  }
  return EditorState(document: document);
}

/// The editor's document, as Markdown.
String markdownOf(EditorState editor) =>
    documentToMarkdown(editor.document).trim();

/// Whether the editor would lose some of `source` writing it back: tables,
/// fenced code (it has no code blocks to read them into) and raw HTML (it
/// becomes plain text), as issue templates' `<!-- -->` comments are. Such
/// Markdown is shown, not edited, so saving can't damage it on GitHub.
bool editsLossily(String source) =>
    source.contains('<!--') ||
    source.split('\n').any((line) {
      final trimmed = line.trimLeft();
      // A GFM table's delimiter row (`|---|`, `--- | ---`), or HTML.
      final delimiter =
          trimmed.contains('|') &&
          trimmed.contains('---') &&
          RegExp(r'^[|\-: \t]+$').hasMatch(trimmed);
      return delimiter ||
          trimmed.startsWith('<') ||
          trimmed.startsWith('```') ||
          trimmed.startsWith('~~~');
    });

/// The box without its editor: `px-3 py-2.5`, `rounded-lg`, the card's
/// background and the input's border (`focused`: input-focus's).
BoxStyler textBoxFrame({bool focused = false}) => BoxStyler()
    .padding(.symmetric(horizontal: TwSpacing.s3(), vertical: TwSpacing.s2_5()))
    .borderRadius(.all(TwRadius.lg()))
    .border(.all(.color(focused ? GD.inputFocus() : GD.input())))
    .color(GD.card());

/// A text box editing `editor`'s Markdown, showing `hint` while empty, with
/// `buttons` at its bottom right while `showButtons`; at least `minHeight`
/// tall. `onChanged` runs after each edit; Shift-Return runs `onSubmit`
/// (its main button's action), as Return makes a new line.
class TextBox extends StatefulWidget {
  const TextBox({
    super.key,
    required this.editor,
    required this.hint,
    this.buttons = const [],
    this.showButtons = true,
    this.minHeight = 44,
    this.autofocus = false,
    this.onChanged,
    this.onSubmit,
  });

  final EditorState editor;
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
  late StreamSubscription<EditorTransactionValue> _edits;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    _edits = widget.editor.transactionStream.listen(
      (_) => widget.onChanged?.call(),
    );
  }

  @override
  void didUpdateWidget(TextBox old) {
    super.didUpdateWidget(old);
    if (old.editor != widget.editor) {
      _edits.cancel();
      _edits = widget.editor.transactionStream.listen(
        (_) => widget.onChanged?.call(),
      );
    }
  }

  @override
  void dispose() {
    _edits.cancel();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Box(
    style: textBoxFrame(focused: _focus.hasFocus),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        GestureDetector(
          // A press below the text puts the caret at its end.
          behavior: HitTestBehavior.translucent,
          onTap: () {
            if (widget.editor.selection != null) return;
            final last = widget.editor.document.root.children.last;
            widget.editor.selection = Selection.collapsed(
              Position(path: last.path, offset: last.delta?.length ?? 0),
            );
          },
          child: RichEditor(
            widget.editor,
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
  );
}

/// appflowy_editor in GitDash's type: [baseText] in Mona Sans, headings a
/// step up the scale each, code in mono on `muted`, the theme's caret and
/// selection. `hint` shows while the document is empty.
///
/// It is as tall as its text, and at least `minHeight`: appflowy_editor
/// lays itself out in an overlay of its own, which needs a bounded height,
/// so the editor is put in a box that follows the end of its document
/// (an empty footer) after each change.
class RichEditor extends StatefulWidget {
  const RichEditor(
    this.editor, {
    super.key,
    this.hint = '',
    this.autofocus = false,
    this.editable = true,
    this.focusNode,
    this.minHeight = 24,
    this.onSubmit,
  });

  final EditorState editor;
  final String hint;
  final bool autofocus;
  final bool editable;
  final FocusNode? focusNode;
  final double minHeight;

  /// Run by Shift-Return, which otherwise breaks the line in its block.
  final VoidCallback? onSubmit;

  @override
  State<RichEditor> createState() => _RichEditorState();
}

class _RichEditorState extends State<RichEditor> {
  final _box = GlobalKey();
  final _end = GlobalKey();
  late double _height = widget.minHeight;
  late StreamSubscription<EditorTransactionValue> _edits = _listen();

  StreamSubscription<EditorTransactionValue> _listen() =>
      widget.editor.transactionStream.listen((_) => _measureLater());

  @override
  void didUpdateWidget(RichEditor old) {
    super.didUpdateWidget(old);
    if (old.editor != widget.editor) {
      _edits.cancel();
      _edits = _listen();
    }
  }

  @override
  void dispose() {
    _edits.cancel();
    super.dispose();
  }

  void _measureLater() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

  /// Fits the box to the document: where its end is, below the box's top
  /// (counting what the editor has scrolled).
  void _measure() {
    if (!mounted) return;
    final box = _box.currentContext?.findRenderObject() as RenderBox?;
    final endContext = _end.currentContext;
    final end = endContext?.findRenderObject() as RenderBox?;
    if (box == null || end == null || !box.attached || !end.attached) return;
    final scrolled = Scrollable.maybeOf(endContext!)?.position.pixels ?? 0;
    final bottom = end.localToGlobal(Offset.zero, ancestor: box).dy + scrolled;
    final height = bottom < widget.minHeight ? widget.minHeight : bottom;
    if ((height - _height).abs() > 0.5) setState(() => _height = height);
  }

  @override
  Widget build(BuildContext context) {
    _measureLater();
    final editor = widget.editor;
    final hint = widget.hint;
    final foreground = GD.foreground.resolve(context);
    final muted = GD.mutedForeground.resolve(context);
    TextStyle style(double size, [FontWeight? weight]) => TextStyle(
      fontFamily: fontSans,
      fontSize: size,
      fontWeight: weight,
      color: foreground,
    );
    final block = standardBlockComponentConfiguration.copyWith(
      padding: (_) => const EdgeInsets.symmetric(vertical: 2),
      placeholderTextStyle: (_, {textSpan}) => style(14).copyWith(color: muted),
    );
    return SizedBox(
      key: _box,
      height: _height,
      child: AppFlowyEditor(
        editorState: editor,
        editable: widget.editable,
        autoFocus: widget.autofocus,
        focusNode: widget.focusNode,
        shrinkWrap: true,
        footer: SizedBox(key: _end, height: 0),
        commandShortcutEvents: [
          if (widget.onSubmit case final submit?)
            CommandShortcutEvent(
              key: 'submit',
              command: 'shift+enter',
              getDescription: () => 'Submit',
              handler: (_) {
                submit();
                return KeyEventResult.handled;
              },
            ),
          ...standardCommandShortcutEvents,
        ],
        blockComponentBuilders: {
          ...standardBlockComponentBuilderMap,
          ParagraphBlockKeys.type: ParagraphBlockComponentBuilder(
            configuration: block.copyWith(placeholderText: (_) => hint),
            // The hint shows in an empty document, focused or not.
            showPlaceholder: (editor, node) =>
                editor.document.root.children.length == 1 &&
                (node.delta?.isEmpty ?? true),
          ),
          HeadingBlockKeys.type: HeadingBlockComponentBuilder(
            configuration: block.copyWith(
              padding: (_) => const EdgeInsets.only(top: 8, bottom: 2),
              placeholderText: (_) => '',
            ),
            textStyleBuilder: (level) => switch (level) {
              1 => style(20, semibold),
              2 => style(18, semibold),
              _ => style(14, semibold),
            },
          ),
          BulletedListBlockKeys.type: BulletedListBlockComponentBuilder(
            configuration: block.copyWith(placeholderText: (_) => ''),
          ),
          NumberedListBlockKeys.type: NumberedListBlockComponentBuilder(
            configuration: block.copyWith(placeholderText: (_) => ''),
          ),
          TodoListBlockKeys.type: TodoListBlockComponentBuilder(
            configuration: block.copyWith(placeholderText: (_) => ''),
          ),
          QuoteBlockKeys.type: QuoteBlockComponentBuilder(
            configuration: block.copyWith(
              placeholderText: (_) => '',
              textStyle: (_, {textSpan}) => style(14).copyWith(color: muted),
            ),
          ),
        },
        editorStyle: EditorStyle.desktop(
          padding: EdgeInsets.zero,
          cursorColor: GD.caret.resolve(context),
          selectionColor: GD.selection.resolve(context),
          textStyleConfiguration: TextStyleConfiguration(
            text: style(14),
            // `text-sm`'s 20px lines.
            lineHeight: 20 / 14,
            bold: const TextStyle(fontWeight: semibold),
            href: TextStyle(
              color: foreground,
              decoration: TextDecoration.underline,
            ),
            code: TextStyle(
              fontFamily: fontMono,
              fontSize: 12,
              color: foreground,
              backgroundColor: GD.muted.resolve(context),
            ),
          ),
        ),
      ),
    );
  }
}

/// Markdown, drawn read-only in the app's text ([baseText]), its headings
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
    final body = style(14, 20);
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
        h3: style(14, 20, semibold),
        h4: style(14, 20, semibold),
        h5: style(14, 20, semibold),
        h6: style(14, 20, semibold),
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
        tableHead: style(14, 20, semibold),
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
