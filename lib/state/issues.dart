/// Issues: the items of the added repositories' GitDash Projects. Changes
/// show at once and go to GitHub behind them; one GitHub refuses is undone
/// and its error shown.
library;

import 'package:signals/signals_flutter.dart';

import '../github/api.dart' as api;
import '../github/api.dart' show ItemKind;
import '../github/graphql.dart';
import 'repositories.dart';
import 'user.dart';

/// An issue's id in [Issues], for as long as the app runs.
extension type const IssueId(int value) implements Object {
  static int _next = 0;

  static IssueId next() => IssueId(_next++);
}

/// GitHub's name for an item with no Status, shown as a column of its own.
const noStatus = 'No Status';

/// What a Status is, by its name: GitHub's default options and those named
/// like them. It colors the task's circle.
enum StatusKind {
  todo,
  inProgress,
  done,

  /// No status, or one GitDash doesn't know.
  other;

  static StatusKind of(String status) {
    final name = status
        .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '')
        .toLowerCase();
    return switch (name) {
      'todo' || 'backlog' || 'ready' => todo,
      'inprogress' || 'doing' || 'inreview' || 'review' => inProgress,
      'done' || 'closed' || 'complete' || 'completed' => done,
      _ => other,
    };
  }
}

class Issue {
  const Issue({
    required this.id,
    required this.repo,
    required this.title,
    required this.status,
    required this.assignedToMe,
    required this.url,
    required this.kind,
    required this.itemId,
    required this.contentId,
  });

  final IssueId id;

  /// The repository whose board it is on.
  final RepoId repo;
  final String title;

  /// One of its board's statuses, or [noStatus].
  final String status;
  final bool assignedToMe;

  /// Its issue or pull request's web page; null for a draft.
  final String? url;

  /// What it is on GitHub.
  final ItemKind kind;

  /// The Project item's node id; null while GitHub is making it.
  final String? itemId;

  /// Its issue's, pull request's or draft's node id; empty while GitHub is
  /// making it.
  final String contentId;

  /// Whether GitHub has it yet (a new issue is being made).
  bool get isPending => itemId == null;

  Issue copyWith({
    String? title,
    String? status,
    bool? assignedToMe,
    String? url,
    String? itemId,
    String? contentId,
  }) => Issue(
    id: id,
    repo: repo,
    title: title ?? this.title,
    status: status ?? this.status,
    assignedToMe: assignedToMe ?? this.assignedToMe,
    url: url ?? this.url,
    kind: kind,
    itemId: itemId ?? this.itemId,
    contentId: contentId ?? this.contentId,
  );
}

/// A new issue's title, Status and place (the issue before it in its
/// column), as GitHub last heard them.
class _Place {
  _Place(this.title, this.status, this.previous);

  String title;
  String status;
  IssueId? previous;
}

final issues = Issues._();

class Issues {
  Issues._();

  final list = signal<List<Issue>>(const []);

  Issue? find(IssueId id) => list.peek().where((i) => i.id == id).firstOrNull;

  void _updateIssue(IssueId id, Issue Function(Issue) f) {
    list.value = [for (final i in list.peek()) i.id == id ? f(i) : i];
  }

  /// Replaces a repository's issues with its board's items, as fetched.
  void setBoard(RepoId repo, List<api.Item> items) {
    final login = userState.user.peek()?.login ?? '';
    list.value = [
      // Issues still being made stay.
      ...list.peek().where((i) => i.repo != repo || i.isPending),
      for (final item in items)
        Issue(
          id: IssueId.next(),
          repo: repo,
          title: item.title,
          status: item.status ?? noStatus,
          assignedToMe: item.assignees.contains(login),
          url: item.url,
          kind: item.kind,
          itemId: item.id,
          contentId: item.contentId,
        ),
    ];
  }

  /// Opens an issue titled `title` in `repo`, with `status` (a column's),
  /// and puts it on the board.
  Future<void> add(RepoId repo, String status, String title) async {
    title = title.trim();
    final repository = repositories.find(repo);
    final t = token;
    final projectId = repository?.projectId;
    if (repository == null || t == null || projectId == null) return;
    if (title.isEmpty) return;
    final id = IssueId.next();
    final previous = list
        .peek()
        .where((i) => i.repo == repo && i.status == status)
        .lastOrNull
        ?.id;
    list.value = [
      ...list.peek(),
      Issue(
        id: id,
        repo: repo,
        title: title,
        status: status,
        assignedToMe: false,
        url: null,
        kind: ItemKind.issue,
        itemId: null,
        contentId: '',
      ),
    ];
    final api.NewIssue issue;
    final String item;
    try {
      issue = await api.createIssue(t, repository.repositoryId, title);
      item = await api.addItem(t, projectId, issue.id);
    } on GitHubError catch (e) {
      list.value = list.peek().where((i) => i.id != id).toList();
      repositories.fail('Could not open "$title": $e');
      return;
    }
    _updateIssue(id, (i) => i.copyWith(contentId: issue.id, url: issue.url));
    // What GitHub has: the new item ends its Project with no Status.
    final synced = _Place(title, noStatus, previous);
    try {
      await _catchUp(id, projectId, t, item, synced);
    } on GitHubError catch (e) {
      repositories.fail('Could not save changes to a new issue: $e');
      repositories.refreshOne(repo);
    }
    // Deleted while GitHub was making it.
    if (find(id) == null) {
      try {
        await api.deleteIssue(t, issue.id);
      } on GitHubError catch (e) {
        repositories.fail('Could not delete a new issue: $e');
        repositories.refreshOne(repo);
      }
      return;
    }
    // Edits from here on go to GitHub as they are made.
    _updateIssue(id, (i) => i.copyWith(itemId: item));
  }

  /// Sends GitHub the edits made to a new issue while it was being made
  /// (its title, Status and place, which [rename] and [moveIssues] only
  /// changed here), until none are left.
  Future<void> _catchUp(
    IssueId id,
    String projectId,
    String token,
    String item,
    _Place synced,
  ) async {
    while (true) {
      final now = find(id);
      if (now == null) return;
      final repository = repositories.find(now.repo);
      final previous = _previousInColumn(id);
      if (now.title != synced.title) {
        await api.renameItem(token, now.kind, now.contentId, now.title);
        synced.title = now.title;
      } else if (now.status != synced.status) {
        final field = repository?.statusField;
        if (field != null) {
          final option = repository!.statusOption(now.status)?.id;
          await api.setItemStatus(token, projectId, item, field, option);
        }
        synced.status = now.status;
      } else if (previous != synced.previous) {
        final after = previous == null ? null : find(previous)?.itemId;
        await api.moveItem(token, projectId, item, after);
        synced.previous = previous;
      } else {
        return;
      }
    }
  }

  /// The issue before `id` in its column, if any.
  IssueId? _previousInColumn(IssueId id) {
    final issue = find(id);
    if (issue == null) return null;
    final column = [
      for (final i in list.peek())
        if (i.repo == issue.repo && i.status == issue.status) i.id,
    ];
    final at = column.indexOf(id);
    return at > 0 ? column[at - 1] : null;
  }

  /// Renames an issue, here and on GitHub; a blank title leaves it as it
  /// was.
  Future<void> rename(IssueId id, String title) async {
    title = title.trim();
    final issue = find(id);
    if (issue == null || title.isEmpty || title == issue.title) return;
    _updateIssue(id, (i) => i.copyWith(title: title));
    // A new issue's title goes to GitHub once it is made.
    if (issue.isPending) return;
    final t = token;
    if (t == null) return;
    try {
      await api.renameItem(t, issue.kind, issue.contentId, title);
    } on GitHubError catch (e) {
      _updateIssue(id, (i) => i.copyWith(title: issue.title));
      repositories.fail('Could not rename "${issue.title}": $e');
    }
  }

  /// Deletes an issue from GitHub; a pull request (which GitHub doesn't
  /// delete) or a draft is taken off the board instead. If GitHub refuses,
  /// it comes back.
  Future<void> delete(IssueId id) async {
    final at = list.peek().indexWhere((i) => i.id == id);
    if (at < 0) return;
    final issue = list.peek()[at];
    list.value = list.peek().where((i) => i.id != id).toList();
    // A new issue is deleted once GitHub has made it.
    final item = issue.itemId;
    final t = token;
    if (item == null || t == null) return;
    final projectId = repositories.find(issue.repo)?.projectId;
    try {
      if (issue.kind == ItemKind.issue) {
        await api.deleteIssue(t, issue.contentId);
      } else if (projectId != null) {
        await api.deleteItem(t, projectId, item);
      }
    } on GitHubError catch (e) {
      final next = [...list.peek()];
      next.insert(at.clamp(0, next.length), issue);
      list.value = next;
      repositories.fail('Could not delete "${issue.title}": $e');
    }
  }

  /// Marks whether the user is one of an issue's assignees (the issue
  /// modal changed them).
  void setAssignedToMe(IssueId id, bool assigned) =>
      _updateIssue(id, (i) => i.copyWith(assignedToMe: assigned));

  /// Moves an issue to the end of the column `status`.
  void setStatus(IssueId id, String status) => moveIssues([id], status, null);

  /// The status circle: marks an issue Done (its board's Done column), or a
  /// Done one Todo again.
  void toggleDone(IssueId id) {
    final issue = find(id);
    final repository = issue == null ? null : repositories.find(issue.repo);
    if (issue == null || repository == null) return;
    final target = StatusKind.of(issue.status) == StatusKind.done
        ? StatusKind.todo
        : StatusKind.done;
    final status = repository.statuses
        .where((s) => StatusKind.of(s.name) == target)
        .firstOrNull;
    if (status != null) setStatus(id, status.name);
  }

  /// Moves `ids` (in that order) to `status`, together before `before`
  /// (null: the column's end), and writes their Status and position to the
  /// Project. GitHub gets their moves one after another, so each follows
  /// the one moved before it. If GitHub refuses, the board is fetched
  /// again.
  Future<void> moveIssues(
    List<IssueId> ids,
    String status,
    IssueId? before,
  ) async {
    final syncs = [for (final id in ids) ?_place(id, status, before)];
    for (final sync in syncs) {
      await sync();
    }
  }

  /// Moves `id` here, returning what syncs it to GitHub, if anything has
  /// to.
  Future<void> Function()? _place(IssueId id, String status, IssueId? before) {
    final issue = find(id);
    if (issue == null || before == id) return null;
    final repository = repositories.find(issue.repo);
    if (repository == null) return null;
    final option = repository.statusOption(status)?.id;
    if (option == null && status != noStatus) return null;
    final statusChanged = issue.status != status;
    final repo = issue.repo;
    List<IssueId> column() => [
      for (final i in list.peek())
        if (i.repo == repo && i.status == status) i.id,
    ];
    final oldColumn = column();
    final next = [...list.peek()];
    final at = next.indexWhere((i) => i.id == id);
    final moved = next.removeAt(at).copyWith(status: status);
    final to = before == null ? -1 : next.indexWhere((i) => i.id == before);
    if (to >= 0) {
      next.insert(to, moved);
    } else {
      next.add(moved);
    }
    list.value = next;
    final newColumn = column();
    if (!statusChanged && _same(oldColumn, newColumn)) return null;
    // A new issue's Status and place go to GitHub once it is made.
    final t = token;
    final projectId = repository.projectId;
    final field = repository.statusField;
    final item = issue.itemId;
    if (t == null || projectId == null || field == null || item == null) {
      return null;
    }
    // The Project item it now follows; none at the column's top.
    final position = newColumn.indexOf(id);
    final after = position > 0 ? find(newColumn[position - 1])?.itemId : null;
    return () async {
      try {
        if (statusChanged) {
          await api.setItemStatus(t, projectId, item, field, option);
        }
        await api.moveItem(t, projectId, item, after);
      } on GitHubError catch (e) {
        repositories.fail('Could not move "${issue.title}" to $status: $e');
        repositories.refreshOne(repo);
      }
    };
  }

  static bool _same(List<IssueId> a, List<IssueId> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// A board: its statuses, each with its issues, after a [noStatus]
  /// column when any issue has no status.
  List<(String, List<Issue>)> board(RepoId repo) {
    final statuses = [
      for (final s in repositories.find(repo)?.statuses ?? const []) s.name,
    ];
    final all = list.value;
    if (all.any((i) => i.repo == repo && i.status == noStatus)) {
      statuses.insert(0, noStatus);
    }
    return [
      for (final status in statuses)
        (
          status,
          all.where((i) => i.repo == repo && i.status == status).toList(),
        ),
    ];
  }

  /// The issues assigned to the user, by repository (those with any).
  List<(String, List<Issue>)> assigned() {
    final all = list.value;
    return [
      for (final repo in repositories.list.value)
        if (all.where((i) => i.repo == repo.id && i.assignedToMe).toList()
            case final mine when mine.isNotEmpty)
          (repo.name, mine),
    ];
  }
}
