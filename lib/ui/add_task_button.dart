/// Figma "AddTaskButton": "Add issue" under a board column ("Add task"
/// under the Inbox's list). Pressed, it opens the task modal ([TaskModal])
/// with that repository and Status chosen.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';

import '../state/repositories.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'icon.dart';
import 'task_modal.dart';

class AddTaskButton extends StatelessWidget {
  const AddTaskButton({super.key, required this.repo, required this.status});

  final RepoId repo;
  final String status;

  @override
  Widget build(BuildContext context) => PressableBox(
    mouseCursor: buttonCursor,
    onPress: () => newTask(repo: repo, status: status),
    style: BoxStyler()
        .padding(
          .symmetric(horizontal: TwSpacing.s3(), vertical: TwSpacing.s2()),
        )
        .borderRadius(.all(TwRadius.lg()))
        .onHovered(.color(GD.accent())),
    child: Row(
      spacing: 8,
      children: [
        const GitIcon(Icons.add),
        Label(
          repo == RepoId.inbox ? 'Add task' : 'Add issue',
          weight: medium,
          color: GD.mutedForeground,
        ),
      ],
    ),
  );
}
