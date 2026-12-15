/// Figma "TaskSectionList": a section of the list view, its title over
/// issue rows.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';

import '../state/issues.dart';
import '../theme/gitdash_theme.dart';
import 'task.dart';
import 'task_section.dart';

class TaskSectionList extends StatelessWidget {
  const TaskSectionList({super.key, required this.name, required this.items});

  final String name;
  final List<Issue> items;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Box(
          style: BoxStyler()
              .padding(.bottom(TwSpacing.s3()))
              .border(.bottom(.color(GD.border()))),
          child: SectionTitle(name),
        ),
        for (final issue in items)
          IssueTask(issue, TaskType.list, key: ValueKey(issue.id)),
      ],
    ),
  );
}
