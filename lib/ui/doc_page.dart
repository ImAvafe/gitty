/// The open doc, in place of its repository's board, centered: rendered
/// (gpt_markdown), or its source as plain text to edit. The page's title
/// row has the toggle between them (also Command-E) and Save, which, as
/// Command-S does, asks for a commit message ([CommitModal]).
library;

import 'package:flutter/material.dart' as material;
import 'package:flutter/widgets.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:mix/mix.dart' show ColorToken;
import 'package:signals/signals_flutter.dart';

import '../github/native.dart';
import '../state/docs.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';

/// The widest the text runs, centered, for lines that read well.
const _maxWidth = 760.0;

class DocPage extends SignalWidget {
  const DocPage({super.key});

  @override
  Widget build(BuildContext context) {
    final open = docs.shown();
    if (open == null) return const SizedBox.shrink();
    if (open.error case final error?) {
      return Label(
        "Couldn't open ${open.doc.path}: $error",
        color: GD.mutedForeground,
      );
    }
    final source = open.source;
    if (source == null) {
      return const Label('Loading...', color: GD.mutedForeground);
    }
    final editing = docs.editing.value;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.only(right: 32, bottom: 32),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: _maxWidth,
              // As tall as the page, so a press below the text reaches it.
              minHeight: constraints.maxHeight - 32,
            ),
            child: editing
                ? _Source(source, key: ObjectKey(source))
                : ListenableBuilder(
                    listenable: source,
                    builder: (context, _) => _Rendered(source.text),
                  ),
          ),
        ),
      ),
    );
  }
}

/// The doc's source, as plain text.
class _Source extends StatelessWidget {
  const _Source(this.controller, {super.key});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => GitTextField(
    controller: controller,
    autofocus: true,
    maxLines: null,
    hint: 'Write something',
    size: TwText.base,
    onChanged: (_) => docs.edited(),
  );
}

/// The doc rendered, in the app's type and colors; links open in the
/// browser.
class _Rendered extends StatelessWidget {
  const _Rendered(this.markdown);

  final String markdown;

  @override
  Widget build(BuildContext context) {
    final foreground = GD.foreground.resolve(context);
    final dark = GD.background.resolve(context).computeLuminance() < 0.5;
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
          h1: style(30, 36, semibold),
          h2: style(24, 32, semibold),
          h3: style(20, 28, semibold),
          h4: style(18, 28, semibold),
          h5: style(16, 24, semibold),
          h6: style(16, 24, semibold),
          hrLineColor: GD.border.resolve(context),
          highlightColor: GD.muted.resolve(context),
          linkColor: dark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
          linkHoverColor: dark
              ? const Color(0xFF93C5FD)
              : const Color(0xFF1D4ED8),
        ),
        child: material.Material(
          type: material.MaterialType.transparency,
          child: GptMarkdown(
            markdown,
            style: style(16, 26),
            codeBuilder: (context, _, code, _) => _CodeBlock(code),
            onLinkTap: (url, _) => openUrl(url),
          ),
        ),
      ),
    );
  }
}

/// A fenced code block: mono on `muted`, scrolling sideways when a line is
/// wider than the page.
class _CodeBlock extends StatelessWidget {
  const _CodeBlock(this.code);

  final String code;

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
          fontSize: 14,
          height: 20 / 14,
          color: GD.foreground.resolve(context),
        ),
      ),
    ),
  );
}
