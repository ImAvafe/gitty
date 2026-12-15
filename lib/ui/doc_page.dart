/// The open doc, in place of its repository's board, centered: rendered
/// (gpt_markdown), or its source to edit in code_forge. The page's title
/// row has the toggle between them (also Command-E) and Save, which, as
/// Command-S does, asks for a commit message ([CommitModal]).
library;

import 'package:flutter/widgets.dart';
import 'package:signals/signals_flutter.dart';

import '../state/docs.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'markdown.dart';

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
    return _PageScroll(
      editing: editing,
      builder: (context, scroll, constraints) {
        // The text's column, centered in the page, clear of the scrollbar.
        final side = ((constraints.maxWidth - 32 - _maxWidth) / 2).clamp(
          0.0,
          double.infinity,
        );
        final column = EdgeInsets.fromLTRB(side, 0, side + 32, 32);
        if (editing) {
          return MarkdownEditor(
            source,
            key: ObjectKey(source),
            autofocus: true,
            scroll: scroll,
            padding: column,
          );
        }
        return SingleChildScrollView(
          controller: scroll,
          padding: column,
          child: ConstrainedBox(
            // As tall as the page, so a press below the text reaches it.
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
            // Not editing, so the source holds still.
            child: MarkdownView(source.text, from: open.doc),
          ),
        );
      },
    );
  }
}

/// The page's one vertical scrollbar, at its edge, the app's own (in
/// place of the editor's), for the rendered doc and its source alike. Each
/// has its own controller: the one going is let go only after the frame
/// the other arrives in, and code_forge reads its controller's one offset
/// as it paints.
class _PageScroll extends StatefulWidget {
  const _PageScroll({required this.editing, required this.builder});

  /// Whether the source shows, else the rendered doc.
  final bool editing;

  final Widget Function(
    BuildContext context,
    ScrollController scroll,
    BoxConstraints constraints,
  )
  builder;

  @override
  State<_PageScroll> createState() => _PageScrollState();
}

class _PageScrollState extends State<_PageScroll> {
  final _rendered = ScrollController();
  final _source = ScrollController();

  @override
  void dispose() {
    _rendered.dispose();
    _source.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    final scroll = widget.editing ? _source : _rendered;
    return behavior.buildScrollbar(
      context,
      // Only this one: none of the scroll views' own.
      ScrollConfiguration(
        behavior: behavior.copyWith(scrollbars: false),
        child: LayoutBuilder(
          builder: (context, constraints) =>
              widget.builder(context, scroll, constraints),
        ),
      ),
      ScrollableDetails.vertical(controller: scroll),
    );
  }
}
