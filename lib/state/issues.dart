/// Issues: the items of the added repositories' GitDash Projects. Changes
/// show at once and go to GitHub behind them; one GitHub refuses is undone
/// and its error shown. Moves (and Status changes) and renames are kept in
/// a history that Command-Z undoes and Command-Shift-Z redoes; deletions
/// and new issues are not.
library;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:signals/signals_flutter.dart';

import '../github/api.dart' as api;
import '../github/api.dart' show ItemKind;
import '../github/details.dart' as details_api;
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

  /// Its web page: its issue's or pull request's, or a draft's item on its
  /// Project; null until GitHub has made it.
  final String? url;

  /// What it is on GitHub.
  final ItemKind kind;

  /// The Project item's node id; null while GitHub is making it.
  final String? itemId;

  /// Its issue's, pull request's or draft's node id; empty while GitHub is
  /// making it.
  final String contentId;

  /// What a fetch can change.
  Object get _fields =>
      (itemId, title, status, assignedToMe, url, kind, contentId);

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

/// A change [Issues.undo] takes back and [Issues.redo] makes again.
class _Change {
  const _Change(this.undo, this.redo);

  final void Function() undo;
  final void Function() redo;
}

/// Where an issue is: its Status, and the issue after it in that column
/// (null: it is last).
typedef _Where = (String, IssueId?);

final issues = Issues._();

class Issues {
  Issues._();

  final list = signal<List<Issue>>(const []);

  /// The changes made, last at the end, and those undone, last undone at
  /// the end.
  final _done = <_Change>[];
  final _undone = <_Change>[];

  /// The changes made in [together], or null outside it.
  List<_Change>? _group;

  /// Changes being undone or redone, or made by [withoutHistory], don't go
  /// in the history.
  bool _replaying = false;

  static const _historyLength = 100;

  void _record(_Change change) {
    if (_replaying) return;
    if (_group case final group?) {
      group.add(change);
      return;
    }
    _done.add(change);
    if (_done.length > _historyLength) _done.removeAt(0);
    _undone.clear();
  }

  void _replay(void Function() f) {
    final was = _replaying;
    _replaying = true;
    try {
      f();
    } finally {
      _replaying = was;
    }
  }

  /// Runs `f`, its changes one step of the history (completing several
  /// tasks at once).
  void together(void Function() f) {
    if (_group != null || _replaying) return f();
    final group = _group = [];
    try {
      f();
    } finally {
      _group = null;
    }
    if (group.isEmpty) return;
    _record(
      _Change(
        () {
          for (final c in group.reversed) {
            c.undo();
          }
        },
        () {
          for (final c in group) {
            c.redo();
          }
        },
      ),
    );
  }

  /// Runs `f` without putting its changes in the history: they follow a
  /// change made elsewhere (a sub-issue closed), which undo wouldn't take
  /// back.
  void withoutHistory(void Function() f) => _replay(f);

  /// Takes back the last change made (or redone); whether there was one.
  bool undo() {
    if (_done.isEmpty) return false;
    final change = _done.removeLast();
    _replay(change.undo);
    _undone.add(change);
    return true;
  }

  /// Makes the last change undone again; whether there was one.
  bool redo() {
    if (_undone.isEmpty) return false;
    final change = _undone.removeLast();
    _replay(change.redo);
    _done.add(change);
    return true;
  }

  /// Where `id` is now.
  _Where? _where(IssueId id) {
    final issue = find(id);
    if (issue == null) return null;
    final column = [
      for (final i in list.peek())
        if (i.repo == issue.repo && i.status == issue.status) i.id,
    ];
    final at = column.indexOf(id);
    return (issue.status, at + 1 < column.length ? column[at + 1] : null);
  }

  Issue? find(IssueId id) => list.peek().where((i) => i.id == id).firstOrNull;

  void _updateIssue(IssueId id, Issue Function(Issue) f) {
    list.value = [for (final i in list.peek()) i.id == id ? f(i) : i];
  }

  /// Replaces a repository's issues with its board's items, as fetched. An
  /// item fetched before keeps its id (it stays picked, or open). If
  /// anything changed, the history is cleared.
  void setBoard(RepoId repo, List<api.Item> items) {
    final login = userState.user.peek()?.login ?? '';
    final old = [
      for (final i in list.peek())
        if (i.repo == repo && !i.isPending) i,
    ];
    final ids = {for (final i in old) i.itemId: i.id};
    final next = [
      // Issues still being made stay.
      ...list.peek().where((i) => i.repo != repo || i.isPending),
      for (final item in items)
        Issue(
          id: ids[item.id] ?? IssueId.next(),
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
    final fetched = next.where((i) => i.repo == repo && !i.isPending);
    if (listEquals(
      [for (final i in old) i._fields],
      [for (final i in fetched) i._fields],
    )) {
      return;
    }
    _done.clear();
    _undone.clear();
    list.value = next;
  }

  /// Assigns the user to `ids`, or unassigns them, here and on GitHub.
  Future<void> assignToMe(List<IssueId> ids, bool assigned) async {
    final t = token;
    final me = userState.user.peek()?.id;
    if (t == null || me == null) return;
    for (final issue in [for (final id in ids) ?find(id)]) {
      if (issue.isPending || issue.assignedToMe == assigned) continue;
      setAssignedToMe(issue.id, assigned);
      try {
        // A draft takes everyone it should have, not the change.
        final all = issue.kind == ItemKind.draftIssue
            ? [
                for (final a in (await details_api.details(
                  t,
                  issue.contentId,
                )).assignees)
                  if (a.id != me) a.id,
                if (assigned) me,
              ]
            : const <String>[];
        await details_api.setAssignees(
          t,
          issue.kind,
          issue.contentId,
          all: all,
          added: [if (assigned) me],
          removed: [if (!assigned) me],
        );
      } on GitHubError catch (e) {
        setAssignedToMe(issue.id, !assigned);
        repositories.fail(
          'Could not change who "${issue.title}" is assigned to: $e',
        );
      }
    }
  }

  /// Opens an issue titled `title` in `repo`, with `status` (a column's),
  /// and puts it on the board. On the Inbox, it is a draft.
  Future<void> add(
    RepoId repo,
    String status,
    String title, {
    String body = '',
    List<details_api.Person> assignees = const [],
  }) async {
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
        assignedToMe: assignees.any((a) => a.id == userState.user.peek()?.id),
        url: null,
        kind: repository.isInbox ? ItemKind.draftIssue : ItemKind.issue,
        itemId: null,
        contentId: '',
      ),
    ];
    final String content;
    final String? url;
    final String item;
    try {
      if (repository.isInbox) {
        final draft = await api.addDraftIssue(
          t,
          projectId,
          title,
          body: body,
          assigneeIds: [for (final a in assignees) a.id],
        );
        (content, url, item) = (draft.draftId, draft.url, draft.itemId);
      } else {
        final issue = await api.createIssue(
          t,
          repository.repositoryId,
          title,
          body: body,
          assigneeIds: [for (final a in assignees) a.id],
        );
        item = await api.addItem(t, projectId, issue.id);
        (content, url) = (issue.id, issue.url);
      }
    } on GitHubError catch (e) {
      list.value = list.peek().where((i) => i.id != id).toList();
      repositories.fail('Could not add "$title": $e');
      return;
    }
    _updateIssue(id, (i) => i.copyWith(contentId: content, url: url));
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
        if (repository.isInbox) {
          await api.deleteItem(t, projectId, item);
        } else {
          await api.deleteIssue(t, content);
        }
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
    final old = issue.title;
    _record(_Change(() => rename(id, old), () => rename(id, title)));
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
    final were = [
      for (final id in ids)
        if (_where(id) case final where?) (id, where),
    ];
    final syncs = [for (final id in ids) ?_place(id, status, before)];
    if (were.any((w) => _where(w.$1) != w.$2)) {
      _record(
        _Change(
          // Last moved, first back: each goes before the issue it was
          // before, GitHub told one after another.
          () => _placeEach([
            for (final (id, (status, next)) in were.reversed)
              (id, status, next),
          ]),
          () => moveIssues(ids, status, before),
        ),
      );
    }
    for (final sync in syncs) {
      await sync();
    }
  }

  /// Moves each issue to its Status, before its issue (as [moveIssues]
  /// does one group), syncing them to GitHub in order.
  Future<void> _placeEach(List<(IssueId, String, IssueId?)> moves) async {
    final syncs = [
      for (final (id, status, before) in moves) ?_place(id, status, before),
    ];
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

  /// The Inbox: its open drafts (any not Done: completed ones don't show),
  /// in its Project's order.
  List<Issue> inbox() => [
    for (final i in list.value)
      if (i.repo == RepoId.inbox && StatusKind.of(i.status) != StatusKind.done)
        i,
  ];

  /// The Status a new Inbox draft gets: its Todo option ([noStatus] until
  /// the Inbox is fetched).
  String inboxOpenStatus() =>
      repositories
          .find(RepoId.inbox)
          ?.statuses
          .where((s) => StatusKind.of(s.name) == StatusKind.todo)
          .firstOrNull
          ?.name ??
      noStatus;

  /// Moves Inbox drafts (`ids`) to `target`'s board as issues in its
  /// repository: each is made an issue (keeping its title, description and
  /// assignees), put on the board in the Status of the same name (else its
  /// first Todo one, else none) and taken out of the Inbox. They leave the
  /// Inbox at once; one GitHub refuses comes back.
  Future<void> moveToBoard(List<IssueId> ids, RepoId target) async {
    final inbox = repositories.find(RepoId.inbox);
    final board = repositories.find(target);
    final t = token;
    final inboxProject = inbox?.projectId;
    final boardProject = board?.projectId;
    if (board == null || board.isInbox || t == null) return;
    if (inboxProject == null || boardProject == null) return;
    final moving = [
      for (final id in ids)
        if (find(id) case final draft?
            when draft.repo == RepoId.inbox && !draft.isPending)
          draft,
    ];
    if (moving.isEmpty) return;
    final gone = {for (final d in moving) d.id};
    list.value = list.peek().where((i) => !gone.contains(i.id)).toList();
    var anyMoved = false;
    for (final draft in moving) {
      var converted = false;
      final status =
          board.statusOption(draft.status) ??
          board.statuses
              .where((s) => StatusKind.of(s.name) == StatusKind.todo)
              .firstOrNull;
      try {
        final issue = await api.convertDraft(
          t,
          draft.itemId!,
          board.repositoryId,
        );
        converted = anyMoved = true;
        // It is an issue now: if what follows fails, it is still one, so it
        // doesn't come back to the Inbox as a draft.
        final item = await api.addItem(t, boardProject, issue);
        if (board.statusField case final field? when status != null) {
          await api.setItemStatus(t, boardProject, item, field, status.id);
        }
        await api.deleteItem(t, inboxProject, draft.itemId!);
      } on GitHubError catch (e) {
        if (!converted) list.value = [...list.peek(), draft];
        repositories.fail(
          'Could not move "${draft.title}" to ${board.title}: $e',
        );
        repositories.refreshOne(RepoId.inbox);
      }
    }
    if (anyMoved) repositories.refreshOne(target);
  }

  /// The issues assigned to the user, by repository (those with any).
  List<(String, List<Issue>)> assigned() {
    final all = list.value;
    return [
      for (final repo in repositories.list.value)
        if (all.where((i) => i.repo == repo.id && i.assignedToMe).toList()
            case final mine when mine.isNotEmpty)
          (repo.title, mine),
    ];
  }
}
