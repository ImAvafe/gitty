/// Markdown, written and read, the same everywhere: [MarkdownEditor], its
/// source in code_forge, and [MarkdownView], it rendered (gpt_markdown).
/// Both come in the docs page's size and, `compact`, the text boxes'.
library;

import 'package:code_forge/code_forge.dart';
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:mix/mix.dart' show ColorToken;
import 'package:re_highlight/languages/markdown.dart';

import '../github/native.dart';
import '../theme/gitdash_theme.dart';

/// A controller holding `source`, to give a [MarkdownEditor].
CodeForgeController markdownController([String source = '']) =>
    CodeForgeController()..text = source;

/// The body's size and line height: the docs page's, or `compact`, the
/// text boxes' (`text-sm`).
(double, double) _body(bool compact) => compact ? (14, 20) : (16, 26);

TextStyle _bodyStyle(BuildContext context, bool compact) {
  final (size, line) = _body(compact);
  return TextStyle(
    fontFamily: fontSans,
    fontSize: size,
    height: line / size,
    color: GD.foreground.resolve(context),
  );
}

/// Links' blue, light or dark.
Color _link(bool dark) =>
    dark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);

bool _dark(BuildContext context) =>
    GD.background.resolve(context).computeLuminance() < 0.5;

/// Markdown's source in code_forge: wrapped like prose, in the app's type
/// and colors, its Markdown marked in them too, without code_forge's
/// scrollbar, gutter or other code tools. `hint` shows while it is empty;
/// Shift-Return runs `onSubmit`.
///
/// With `minHeight` it is as tall as its text (and at least that), for a
/// box among other things; else it fills its space and scrolls (`scroll`,
/// for a scrollbar of the page's own), its text inset by `padding`.
class MarkdownEditor extends StatefulWidget {
  const MarkdownEditor(
    this.controller, {
    super.key,
    this.compact = false,
    this.hint = '',
    this.autofocus = false,
    this.focusNode,
    this.scroll,
    this.padding = EdgeInsets.zero,
    this.minHeight,
    this.onSubmit,
  });

  final CodeForgeController controller;
  final bool compact;
  final String hint;
  final bool autofocus;
  final FocusNode? focusNode;
  final ScrollController? scroll;
  final EdgeInsets padding;
  final double? minHeight;
  final VoidCallback? onSubmit;

  @override
  State<MarkdownEditor> createState() => _MarkdownEditorState();
}

class _MarkdownEditorState extends State<MarkdownEditor> {
  late bool _empty = widget.controller.text.isEmpty;
  double? _width;
  TextStyle? _style;
  double? _height;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(MarkdownEditor old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _changed();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  /// Rebuilds only when the hint comes or goes or the height changes, not
  /// for each caret move.
  void _changed() {
    final empty = widget.controller.text.isEmpty;
    final height = _measure();
    if (empty != _empty || height != _height) {
      setState(() {
        _empty = empty;
        _height = height;
      });
    }
  }

  /// The text's height at the editor's width, as it wraps there.
  double? _measure() {
    final min = widget.minHeight;
    final width = _width;
    final style = _style;
    if (min == null || width == null || style == null) return null;
    final painter = TextPainter(
      text: TextSpan(text: '${widget.controller.text} ', style: style),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width - widget.padding.horizontal);
    final height = painter.height + widget.padding.vertical;
    painter.dispose();
    return height < min ? min : height;
  }

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    final submit = widget.onSubmit;
    if (submit == null ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.enter ||
        !HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    submit();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    Color c(ColorToken token) => token.resolve(context);
    final compact = widget.compact;
    final style = _bodyStyle(context, compact);
    final muted = c(GD.mutedForeground);
    final link = _link(_dark(context));
    final editor = CodeForge(
      controller: widget.controller,
      focusNode: widget.focusNode,
      verticalScrollController: widget.scroll,
      innerPadding: widget.padding,
      scrollbarDecoration: const ScrollbarDecoration(
        thickness: 0,
        thumbColor: Color(0x00000000),
        interactive: false,
        showLineNumberIndicator: false,
      ),
      language: langMarkdown,
      editorTheme: {
        'root': TextStyle(
          color: style.color,
          backgroundColor: c(compact ? GD.card : GD.background),
        ),
        'section': const TextStyle(fontWeight: semibold),
        'strong': const TextStyle(fontWeight: semibold),
        'emphasis': const TextStyle(fontStyle: FontStyle.italic),
        'quote': TextStyle(color: muted, fontStyle: FontStyle.italic),
        'bullet': TextStyle(color: muted),
        'code': TextStyle(
          fontFamily: fontMono,
          fontSize: compact ? 12 : 14,
          backgroundColor: c(GD.muted),
        ),
        'link': TextStyle(color: link),
        'string': TextStyle(color: link),
        'symbol': TextStyle(color: muted),
      },
      codeForgeFeatures: CodeForgeFeatures(
        autoFocus: widget.autofocus,
        lineWrap: true,
        useSpaceAsTab: true,
        enableMinimap: false,
        enableGutter: false,
        enableFolding: false,
        enableGuideLines: false,
        enableBracketPairMatching: false,
        enableLocalSuggestions: false,
      ),
      codeForgeStyling: CodeForgeStyling(
        textStyle: style,
        selectionStyle: CodeSelectionStyle(
          cursorColor: c(GD.caret),
          selectionColor: c(GD.selection),
          cursorBubbleColor: c(GD.caret),
        ),
      ),
    );
    final field = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _key,
      child: Stack(
        children: [
          Positioned.fill(child: editor),
          if (_empty && widget.hint.isNotEmpty)
            Positioned(
              left: widget.padding.left,
              top: widget.padding.top,
              child: IgnorePointer(
                child: Text(widget.hint, style: style.copyWith(color: muted)),
              ),
            ),
        ],
      ),
    );
    if (widget.minHeight == null) return field;
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth;
        _style = style;
        _height = _measure();
        return SizedBox(height: _height, child: field);
      },
    );
  }
}

/// Markdown rendered read-only, in the app's type and colors, selectable;
/// its links open in the browser. HTML comments (issue templates' notes)
/// show nothing, as on GitHub.
class MarkdownView extends StatelessWidget {
  const MarkdownView(this.markdown, {super.key, this.compact = false});

  final String markdown;
  final bool compact;

  static final _comments = RegExp(r'<!--[\s\S]*?-->');

  @override
  Widget build(BuildContext context) {
    final foreground = GD.foreground.resolve(context);
    final dark = _dark(context);
    final brightness = dark ? Brightness.dark : Brightness.light;
    TextStyle style(double size, double line, [FontWeight? weight]) =>
        TextStyle(
          fontFamily: fontSans,
          fontSize: size,
          height: line / size,
          fontWeight: weight,
          color: foreground,
        );
    Color c(ColorToken token) => token.resolve(context);
    // gpt_markdown's blocks (code, tables, quotes, checkboxes) take their
    // colors from Material's theme: GitDash's, in its light or dark.
    return material.Theme(
      data: material.ThemeData(
        brightness: brightness,
        fontFamily: fontSans,
        colorScheme: material.ColorScheme(
          brightness: brightness,
          primary: c(GD.primary),
          onPrimary: c(GD.primaryForeground),
          secondary: c(GD.secondary),
          onSecondary: foreground,
          error: c(GD.destructive),
          onError: c(GD.destructiveForeground),
          surface: c(GD.background),
          onSurface: foreground,
          onSurfaceVariant: c(GD.mutedForeground),
          surfaceContainer: c(GD.muted),
          surfaceContainerHighest: c(GD.muted),
          outline: c(GD.border),
          outlineVariant: c(GD.border),
          inverseSurface: foreground,
          onInverseSurface: c(GD.background),
        ),
      ),
      child: GptMarkdownTheme(
        gptThemeData: GptMarkdownThemeData(
          brightness: brightness,
          h1: compact ? style(20, 28, semibold) : style(24, 32, semibold),
          h2: compact ? style(18, 28, semibold) : style(20, 28, semibold),
          h3: compact ? style(14, 20, semibold) : style(18, 26, semibold),
          h4: compact ? style(14, 20, semibold) : style(16, 24, semibold),
          h5: compact ? style(14, 20, semibold) : style(16, 24, semibold),
          h6: compact ? style(14, 20, semibold) : style(16, 24, semibold),
          hrLineColor: GD.border.resolve(context),
          highlightColor: GD.muted.resolve(context),
          linkColor: dark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
          linkHoverColor: _link(dark),
        ),
        child: material.Material(
          type: material.MaterialType.transparency,
          // The rendered text can be selected and copied.
          child: material.SelectionArea(
            child: GptMarkdown(
              markdown.replaceAll(_comments, '').trim(),
              style: style(_body(compact).$1, _body(compact).$2),
              codeBuilder: (context, _, code, _) => _CodeBlock(code, compact),
              onLinkTap: (url, _) => openUrl(url),
            ),
          ),
        ),
      ),
    );
  }
}

/// A fenced code block: mono on `muted`, scrolling sideways when a line is
/// wider than its column.
class _CodeBlock extends StatelessWidget {
  const _CodeBlock(this.code, this.compact);

  final String code;
  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: GD.muted.resolve(context),
      borderRadius: BorderRadius.circular(6),
    ),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Text(
        code,
        style: TextStyle(
          fontFamily: fontMono,
          fontSize: compact ? 12 : 14,
          height: compact ? 16 / 12 : 20 / 14,
          color: GD.foreground.resolve(context),
        ),
      ),
    ),
  );
}
