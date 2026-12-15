/// Figma "IssuesPage": a repository's board, a task section per status. A
/// repository whose GitDash Project was deleted on GitHub shows a prompt to
/// remove it from GitDash instead.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../state/issues.dart';
import '../state/repositories.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'task_section.dart';

class IssuesPage extends SignalWidget {
  const IssuesPage(this.repo, {super.key});

  final RepoId repo;

  @override
  Widget build(BuildContext context) {
    final repository = repositories.find(repo);
    if (repository != null && repository.projectId == null) {
      return _ProjectGone(repo: repo, name: repository.name);
    }
    final board = issues.board(repo);
    // Reaches the window's right edge, past the page's padding, as in
    // Figma.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(right: 32),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        // Tailwind's `gap-4`, less the columns' `-m-1` on both sides.
        spacing: 16 - 8,
        children: [
          for (final (status, items) in board)
            TaskSection(
              key: ValueKey(status),
              repo: repo,
              name: status,
              items: items,
            ),
        ],
      ),
    );
  }
}

/// The board's Project is gone from GitHub: offers to remove the board.
class _ProjectGone extends StatelessWidget {
  const _ProjectGone({required this.repo, required this.name});

  final RepoId repo;
  final String name;

  @override
  Widget build(BuildContext context) => Center(
    child: Box(
      style: BoxStyler()
          .width(400)
          .padding(.all(TwSpacing.s6()))
          .borderRadius(.all(TwRadius.xl()))
          .border(.all(.color(GD.border())))
          .color(GD.card()),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          const Label(
            "This board's Project was deleted",
            size: TwText.lg,
            weight: semibold,
          ),
          Label(
            '“$name - GitDash” is no longer on GitHub. Remove $name from '
            'GitDash? You can add it again later to make a new Project.',
            weight: medium,
            color: GD.mutedForeground,
            align: TextAlign.center,
          ),
          PressableBox(
            mouseCursor: buttonCursor,
            onPress: () => repositories.remove(repo),
            style: BoxStyler()
                .padding(
                  .symmetric(
                    horizontal: TwSpacing.s4(),
                    vertical: TwSpacing.s2(),
                  ),
                )
                .borderRadius(.all(TwRadius.lg()))
                .color(GD.destructive()),
            child: const Label(
              'Remove from GitDash',
              weight: semibold,
              color: GD.destructiveForeground,
            ),
          ),
        ],
      ),
    ),
  );
}
