/// The Inbox: the user's drafts, in their own GitHub Project (linked to no
/// repository), as one list. A draft is open or done (the Project's Status
/// is Todo or Done): done ones don't show, and a draft's circle completes
/// it. Its menu, or a drag onto a sidebar board, moves it to that board as
/// an issue.
library;

import 'package:flutter/widgets.dart';
import 'package:signals/signals_flutter.dart';

import '../state/issues.dart';
import '../state/repositories.dart';
import '../theme/gitdash_theme.dart';
import 'add_task_button.dart';
import 'common.dart';
import 'task.dart';

class InboxPage extends SignalWidget {
  const InboxPage({super.key});

  @override
  Widget build(BuildContext context) {
    final inbox = repositories.inbox.value;
    if (inbox == null || inbox.projectId == null) {
      return Padding(
        padding: const EdgeInsets.only(right: 32),
        child: Label(
          repositories.loading.value
              ? 'Setting up the Inbox…'
              : 'The Inbox is set up when boards next load.',
          color: GD.mutedForeground,
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.only(right: 32, bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final draft in issues.inbox())
            IssueTask(draft, TaskType.list, key: ValueKey(draft.id)),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: AddTaskButton(
              repo: RepoId.inbox,
              status: issues.inboxOpenStatus(),
            ),
          ),
        ],
      ),
    );
  }
}
