/// Figma "SearchModal": a search bar over the results, shown over the
/// window. The sidebar's Search (or Command-K) opens it; Escape, the
/// dismiss button or a press beside it closes it, and a result goes where
/// it leads.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../state/search.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'icon.dart';
import 'modal.dart';
import 'task.dart' show StatusCircle;

class SearchModal extends StatefulWidget {
  const SearchModal({super.key});

  @override
  State<SearchModal> createState() => _SearchModalState();
}

class _SearchModalState extends State<SearchModal> {
  final _query = TextEditingController(text: search.query.peek());

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ModalFrame(
    onClose: search.close,
    width: 512,
    backdrop: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _searchBar(),
        SignalBuilder(
          builder: (context) {
            // Each section with the place of its first result.
            var start = 0;
            final highlighted = search.highlighted.value;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (title, results) in search.results())
                  _Section(
                    title: title,
                    results: results,
                    first: (start += results.length) - results.length,
                    highlighted: highlighted,
                  ),
                if (search.searching.value)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Label(
                      'Searching GitHub…',
                      size: TwText.sm,
                      weight: medium,
                      color: GD.mutedForeground,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );

  /// Figma "SearchBar": the search icon and field, and the dismiss button.
  Widget _searchBar() => Box(
    style: BoxStyler()
        .padding(
          .symmetric(horizontal: TwSpacing.s4(), vertical: TwSpacing.s3()),
        )
        .border(.bottom(.color(GD.input()))),
    child: Row(
      spacing: 8,
      children: [
        const GitIcon(Icons.search, color: GD.mutedForeground),
        Expanded(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
                return KeyEventResult.ignored;
              }
              switch (event.logicalKey) {
                case LogicalKeyboardKey.arrowDown:
                  search.moveHighlight(1);
                case LogicalKeyboardKey.arrowUp:
                  search.moveHighlight(-1);
                default:
                  return KeyEventResult.ignored;
              }
              return KeyEventResult.handled;
            },
            child: GitTextField(
              controller: _query,
              hint: 'Search...',
              size: baseText,
              weight: medium,
              autofocus: true,
              onChanged: search.setQuery,
              onSubmitted: (_) => search.chooseHighlighted(),
              onEscape: search.close,
            ),
          ),
        ),
        IconButton(
          Icons.dismiss,
          padding: 0,
          hover: GD.secondary,
          color: GD.mutedForeground,
          onPress: search.close,
        ),
      ],
    ),
  );
}

/// A section of results: its title over them.
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.results,
    required this.first,
    required this.highlighted,
  });

  final String title;
  final List<SearchResult> results;
  final int first;
  final int highlighted;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 24,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Label(
              title,
              size: TwText.sm,
              weight: medium,
              color: GD.mutedForeground,
            ),
          ),
        ),
        for (final (i, result) in results.indexed)
          _Result(result: result, highlighted: highlighted == first + i),
      ],
    ),
  );
}

/// Figma "SearchResult": an icon and a name; gray on hover and while the
/// keyboard is on it.
class _Result extends StatelessWidget {
  const _Result({required this.result, required this.highlighted});

  final SearchResult result;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => PressableBox(
    mouseCursor: buttonCursor,
    onPress: () => search.choose(result),
    style: BoxStyler()
        .padding(
          .symmetric(horizontal: TwSpacing.s4(), vertical: TwSpacing.s3()),
        )
        .color(highlighted ? GD.secondary() : const Color(0x00000000))
        .onHovered(.color(GD.secondary())),
    child: Row(
      spacing: 8,
      children: [
        switch (result) {
          IssueResult(:final status) => StatusCircle(status, size: 20),
          RepositoryResult() => const GitIcon(Icons.book),
          DocResult() => const GitIcon(Icons.document),
        },
        Expanded(child: Label(result.label, weight: medium, maxLines: 1)),
      ],
    ),
  );
}
