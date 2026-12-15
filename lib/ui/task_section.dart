/// Figma "TaskSection": a board column, its title over issue cards and the
/// add button. The column is as tall as the board; its cards scroll under
/// the title.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../state/issues.dart';
import '../state/repositories.dart';
import '../theme/gitdash_theme.dart';
import 'add_task_button.dart';
import 'common.dart';
import 'drag.dart';
import 'icon.dart';
import 'task.dart';

class TaskSection extends StatelessWidget {
  const TaskSection({
    super.key,
    required this.repo,
    required this.name,
    required this.items,
  });

  final RepoId repo;
  final String name;
  final List<Issue> items;

  /// The column under a dragged card lights up, unless the card is
  /// already in it.
  bool _target() {
    final card = boardDrag.dragging.value;
    if (card == null) return false;
    return boardDrag.over.value == name && issues.find(card)?.status != name;
  }

  @override
  Widget build(BuildContext context) => DragRegistration(
    register: (owner, key) => boardDrag.registerColumn(owner, repo, name, key),
    unregister: boardDrag.unregister,
    child: Transform.translate(
      // Tailwind's `-m-1`: the drop target's room, outside the column.
      offset: const Offset(-4, -4),
      child: SignalBuilder(
        builder: (context) => Box(
          style: BoxStyler()
              .width(320)
              .padding(.all(TwSpacing.s1()))
              .color(_target() ? GD.dropTarget() : const Color(0x00000000)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              SectionTitle(name),
              Expanded(
                child: SingleChildScrollView(
                  child: Padding(
                    // Room for the drop line above the first card.
                    padding: const EdgeInsets.only(top: 4, bottom: 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropLine(status: name, after: null, height: 0),
                        for (final issue in items) ...[
                          IssueTask(
                            issue,
                            TaskType.board,
                            key: ValueKey(issue.id),
                          ),
                          DropLine(status: name, after: issue.id),
                        ],
                        AddTaskButton(repo: repo, status: name),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A section's "Title": a chevron and its name (shared with the list).
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 24,
    child: Row(
      spacing: 6,
      children: [
        const GitIcon(Icons.chevron, size: 16),
        Label(name, weight: semibold),
      ],
    ),
  );
}

/// The green line where a dragged card would land: in `status`, after the
/// card `after` (null: above the first). It is the gap between two cards
/// (`height`, Figma's 6), the line drawn in its middle.
class DropLine extends StatelessWidget {
  const DropLine({
    super.key,
    required this.status,
    required this.after,
    this.height = 6,
  });

  final String status;
  final IssueId? after;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: OverflowBox(
      minHeight: 2,
      maxHeight: 2,
      child: SignalBuilder(
        builder: (context) {
          final here = boardDrag.slot.value == (status, after);
          return Box(
            style: BoxStyler()
                .height(2)
                .borderRadius(.all(TwRadius.full()))
                .color(here ? GD.success() : const Color(0x00000000)),
          );
        },
      ),
    ),
  );
}
