/// The issue modal: which issue it shows, and what it loaded of it from
/// GitHub (description, assignees, sub-issues, comments). Changes show at
/// once and go to GitHub behind them; one GitHub refuses is shown, and the
/// details are loaded again.
///
/// It shows a board's card, or an issue on no board (a sub-issue opened
/// from its parent: a [Loose] one), and keeps what it showed before, for
/// Back.
library;

import 'package:signals/signals_flutter.dart';

import '../github/api.dart' as api;
import '../github/api.dart' show ItemKind;
import '../github/details.dart' as details_api;
import '../github/details.dart' show Details, Person, RepositoryName, SubIssue;
import '../github/graphql.dart';
import 'issues.dart';
import 'repositories.dart';
import 'user.dart';

sealed class Loaded {
  const Loaded();
}

class Loading extends Loaded {
  const Loading();
}

class Ready extends Loaded {
  const Ready(this.details);

  final Details details;
}

class LoadFailed extends Loaded {
  const LoadFailed(this.message);

  final String message;
}

/// What the modal shows: a board's card, or an issue on no board.
sealed class Shown {
  const Shown();

  /// Whether both are the same issue (a loose one's title may differ).
  bool same(Shown other) => switch ((this, other)) {
    (CardShown(id: final a), CardShown(id: final b)) => a == b,
    (Loose(contentId: final a), Loose(contentId: final b)) => a == b,
    _ => false,
  };
}

class CardShown extends Shown {
  const CardShown(this.id);

  final IssueId id;
}

/// An issue the modal shows that isn't on a board (a sub-issue): what it
/// knows of it besides its details.
class Loose extends Shown {
  const Loose({
    required this.contentId,
    required this.title,
    required this.url,
    required this.closed,
    required this.repository,
  });

  final String contentId;
  final String title;
  final String url;
  final bool closed;
  final RepositoryName repository;

  Loose copyWith({String? title, bool? closed}) => Loose(
    contentId: contentId,
    title: title ?? this.title,
    url: url,
    closed: closed ?? this.closed,
    repository: repository,
  );
}

/// The shown issue, as GitHub calls need it.
class Subject {
  const Subject({
    required this.contentId,
    required this.kind,
    required this.card,
    required this.repository,
    required this.pending,
  });

  final String contentId;
  final ItemKind kind;

  /// Its card, if it is on a board.
  final IssueId? card;
  final RepositoryName repository;

  /// GitHub is still making it.
  final bool pending;
}

final issueView = IssueView._();

class IssueView {
  IssueView._();

  /// The issue the modal shows; null while it is closed.
  final open = signal<Shown?>(null);

  /// What was shown before it (it was opened from them: a sub-issue's
  /// parent), latest last: Back returns to it.
  final back = signal<List<Shown>>(const []);
  final details = signal<Loaded>(const Loading());

  /// The people who can be assigned to its repository's issues, once asked
  /// for (the Add assignee menu).
  final assignable = signal<List<Person>?>(null);

  /// Whether listing them failed (opening the menu again tries again).
  final assignableFailed = signal(false);

  /// What they are being listed for.
  Shown? _listing;

  /// Each issue's details as last seen, by content id.
  final _cache = <String, Details>{};

  /// Drops them (signing out).
  void forget() => _cache.clear();

  /// Opens the modal on the card `id` and loads its details.
  void show(IssueId id) {
    back.value = const [];
    _go(CardShown(id));
  }

  void _go(Shown shown) {
    batch(() {
      open.value = shown;
      // What was fetched before shows until it is fetched again.
      final cached = _cache[subject()?.contentId];
      details.value = cached == null ? const Loading() : Ready(cached);
      assignable.value = null;
      assignableFailed.value = false;
      _listing = null;
    });
    _load();
  }

  /// Opens a sub-issue of the shown issue: its card if it is on a board,
  /// else the issue itself. Back returns to the parent.
  void showSubIssue(SubIssue sub) {
    final current = open.peek();
    if (current == null) return;
    back.value = [...back.peek(), current];
    final card = _cardOf(sub.id);
    _go(
      card != null
          ? CardShown(card)
          : Loose(
              contentId: sub.id,
              title: sub.title,
              url: sub.url,
              closed: sub.closed,
              repository: sub.repository,
            ),
    );
  }

  /// Shows what was shown before, or closes the modal.
  void goBack() {
    final stack = back.peek();
    if (stack.isEmpty) return close();
    back.value = stack.sublist(0, stack.length - 1);
    _go(stack.last);
  }

  void close() => batch(() {
    open.value = null;
    back.value = const [];
  });

  /// The shown issue, for GitHub calls.
  Subject? subject() {
    switch (open.peek()) {
      case CardShown(:final id):
        final issue = issues.find(id);
        if (issue == null) return null;
        final r = repositories.find(issue.repo);
        return Subject(
          pending: issue.isPending,
          contentId: issue.contentId,
          kind: issue.kind,
          card: id,
          repository: RepositoryName(
            id: r?.repositoryId ?? '',
            nameWithOwner: r?.nameWithOwner ?? '',
          ),
        );
      case final Loose loose:
        return Subject(
          contentId: loose.contentId,
          kind: ItemKind.issue,
          card: null,
          repository: loose.repository,
          pending: false,
        );
      case null:
        return null;
    }
  }

  /// Whether `shown` is still what the modal shows.
  bool _showing(Shown shown) => open.peek()?.same(shown) ?? false;

  void _updateLoose(Loose Function(Loose) f) {
    if (open.peek() case final Loose loose) open.value = f(loose);
  }

  /// Renames the shown issue.
  void rename(String title) {
    title = title.trim();
    final subject = this.subject();
    if (subject == null || title.isEmpty) return;
    if (subject.card != null) {
      issues.rename(subject.card!, title);
      return;
    }
    _updateLoose((l) => l.copyWith(title: title));
    _send(
      'rename the issue',
      (t, issue) => api.renameItem(t, issue.kind, issue.contentId, title),
    );
  }

  /// Marks the shown issue Done (closes it), or a Done one Todo (reopens
  /// it).
  void toggleDone() {
    final subject = this.subject();
    if (subject == null) return;
    if (subject.card != null) {
      issues.toggleDone(subject.card!);
      return;
    }
    if (open.peek() case final Loose loose) {
      final closed = !loose.closed;
      _updateLoose((l) => l.copyWith(closed: closed));
      _send(
        'change the issue',
        (t, issue) => details_api.setClosed(t, issue.contentId, closed),
      );
    }
  }

  /// Deletes the shown issue, then shows what was shown before it.
  void delete() {
    final subject = this.subject();
    if (subject == null) return;
    if (subject.card != null) {
      issues.delete(subject.card!);
    } else if (token case final t?) {
      api.deleteIssue(t, subject.contentId).catchError((Object error) {
        repositories.fail('Could not delete the issue: $error');
      });
    }
    goBack();
  }

  /// Loads the shown issue's details (again).
  Future<void> _load() async {
    final issue = subject();
    final t = token;
    final shown = open.peek();
    if (issue == null || t == null || shown == null) return;
    if (issue.pending) {
      // GitHub is still making it: nothing to load but its title.
      details.value = const Ready(Details(viewerCanUpdate: true));
      return;
    }
    final before = details.peek();
    Loaded result;
    try {
      result = Ready(await details_api.details(t, issue.contentId));
    } on GitHubError catch (e) {
      final message = 'Could not load this issue: $e';
      if (before is Ready) return repositories.fail(message);
      result = LoadFailed(message);
    }
    // Another issue was opened meanwhile, or the modal closed.
    if (!_showing(shown)) return;
    // Changed here meanwhile: what came may be from before the change.
    if (!identical(details.peek(), before)) return _load();
    details.value = result;
    if (result case Ready(details: final d)) _cache[issue.contentId] = d;
  }

  void _update(Details Function(Details) f) {
    if (details.peek() case Ready(details: final d)) {
      final next = f(d);
      details.value = Ready(next);
      if (subject() case final issue?) _cache[issue.contentId] = next;
    }
  }

  /// Runs a change on GitHub for the shown issue; if GitHub refuses, shows
  /// `what` failed and loads the details again.
  Future<void> _send(
    String what,
    Future<void> Function(String token, Subject issue) change,
  ) async {
    final issue = subject();
    final t = token;
    final shown = open.peek();
    if (issue == null || t == null || shown == null) return;
    try {
      await change(t, issue);
    } on GitHubError catch (e) {
      repositories.fail('Could not $what: $e');
      if (_showing(shown)) _load();
    }
  }

  void setBody(String body) {
    _update((d) => d.copyWith(body: body));
    _send(
      'save the description',
      (t, issue) => details_api.setBody(t, issue.kind, issue.contentId, body),
    );
  }

  /// Loads who can be assigned, once per opening.
  Future<void> loadAssignable() async {
    final issue = subject();
    final t = token;
    final shown = open.peek();
    if (issue == null || t == null || shown == null) return;
    if (assignable.peek() != null || identical(_listing, shown)) return;
    // An Inbox draft has no repository to ask: the user is who it is for.
    if (issue.repository.id.isEmpty) {
      final me = userState.user.peek();
      assignable.value = [
        if (me != null)
          Person(
            id: me.id,
            login: me.login,
            avatarUrl: 'https://github.com/${me.login}.png',
          ),
      ];
      return;
    }
    _listing = shown;
    assignableFailed.value = false;
    try {
      final people = await details_api.assignableUsers(t, issue.repository.id);
      if (identical(_listing, shown)) assignable.value = people;
    } on GitHubError catch (e) {
      if (identical(_listing, shown)) assignableFailed.value = true;
      repositories.fail('Could not list who can be assigned: $e');
    }
    if (identical(_listing, shown)) _listing = null;
  }

  void addAssignee(Person person) {
    _update(
      (d) => d.assignees.any((a) => a.id == person.id)
          ? d
          : d.copyWith(assignees: [...d.assignees, person]),
    );
    _sendAssignees([person.id], const []);
  }

  void removeAssignee(String id) {
    _update(
      (d) =>
          d.copyWith(assignees: d.assignees.where((a) => a.id != id).toList()),
    );
    _sendAssignees(const [], [id]);
  }

  void _sendAssignees(List<String> added, List<String> removed) {
    final loaded = details.peek();
    if (loaded is! Ready) return;
    final all = [for (final a in loaded.details.assignees) a.id];
    // The board's "assigned to me" follows.
    final me = userState.user.peek()?.login;
    if (subject()?.card case final card?) {
      issues.setAssignedToMe(
        card,
        loaded.details.assignees.any((a) => a.login == me),
      );
    }
    _send(
      'change the assignees',
      (t, issue) => details_api.setAssignees(
        t,
        issue.kind,
        issue.contentId,
        all: all,
        added: added,
        removed: removed,
      ),
    );
  }

  /// Comments `body`: true once GitHub has it, false if it refused (the
  /// error shown).
  Future<bool> addComment(String body) async {
    final issue = subject();
    final t = token;
    final shown = open.peek();
    body = body.trim();
    if (issue == null || t == null || shown == null || body.isEmpty) {
      return false;
    }
    try {
      final comment = await details_api.addComment(t, issue.contentId, body);
      if (_showing(shown)) {
        _update((d) => d.copyWith(comments: [...d.comments, comment]));
      }
      return true;
    } on GitHubError catch (e) {
      repositories.fail('Could not comment: $e');
      return false;
    }
  }

  void editComment(String id, String body) {
    body = body.trim();
    if (body.isEmpty) return;
    _update(
      (d) => d.copyWith(
        comments: [
          for (final c in d.comments) c.id == id ? c.withBody(body) : c,
        ],
      ),
    );
    _send('edit the comment', (t, _) => details_api.editComment(t, id, body));
  }

  void deleteComment(String id) {
    _update(
      (d) => d.copyWith(comments: d.comments.where((c) => c.id != id).toList()),
    );
    _send('delete the comment', (t, _) => details_api.deleteComment(t, id));
  }

  /// Closes a sub-issue, or reopens a closed one. If it is on a board, its
  /// card moves to Done (or Todo) too.
  void toggleSubIssue(String id) {
    final loaded = details.peek();
    if (loaded is! Ready) return;
    final sub = loaded.details.subIssues.where((s) => s.id == id).firstOrNull;
    if (sub == null) return;
    final closed = !sub.closed;
    _update(
      (d) => d.copyWith(
        subIssues: [
          for (final s in d.subIssues)
            s.id == id ? s.copyWith(state: closed ? 'CLOSED' : 'OPEN') : s,
        ],
      ),
    );
    final card = _cardOf(id);
    final issue = card == null ? null : issues.find(card);
    if (issue != null) {
      final isDone = StatusKind.of(issue.status) == StatusKind.done;
      if (isDone != closed) {
        issues.withoutHistory(() => issues.toggleDone(issue.id));
      }
    }
    _send(
      'change the sub-issue',
      (t, _) => details_api.setClosed(t, id, closed),
    );
  }

  /// Assigns the user to the sub-issues `ids`, or unassigns them, here (and
  /// on their cards, if they have them) and on GitHub.
  Future<void> assignSubIssues(List<String> ids, bool assigned) async {
    final t = token;
    final me = userState.user.peek();
    final loaded = details.peek();
    final shown = open.peek();
    if (t == null || me == null || shown == null || loaded is! Ready) return;
    final subs = [
      for (final s in loaded.details.subIssues)
        if (ids.contains(s.id) && s.assignees.contains(me.login) != assigned) s,
    ];
    void mark(String id, bool assigned) {
      _update(
        (d) => d.copyWith(
          subIssues: [
            for (final s in d.subIssues)
              s.id != id
                  ? s
                  : s.copyWith(
                      assignees: [
                        ...s.assignees.where((a) => a != me.login),
                        if (assigned) me.login,
                      ],
                    ),
          ],
        ),
      );
      if (_cardOf(id) case final card?) {
        issues.setAssignedToMe(card, assigned);
      }
    }

    for (final sub in subs) {
      mark(sub.id, assigned);
      try {
        await details_api.setAssignees(
          t,
          ItemKind.issue,
          sub.id,
          all: const [],
          added: [if (assigned) me.id],
          removed: [if (!assigned) me.id],
        );
      } on GitHubError catch (e) {
        repositories.fail(
          'Could not change who "${sub.title}" is assigned to: $e',
        );
        if (_showing(shown)) await _load();
        if (_cardOf(sub.id) case final card?) {
          issues.setAssignedToMe(card, !assigned);
        }
      }
    }
  }

  /// Deletes the sub-issue `id` on GitHub (and its card, if it has one).
  void deleteSubIssue(String id) {
    _update(
      (d) =>
          d.copyWith(subIssues: d.subIssues.where((s) => s.id != id).toList()),
    );
    final card = _cardOf(id);
    if (card != null) {
      issues.delete(card);
      return;
    }
    _send('delete the sub-issue', (t, _) => api.deleteIssue(t, id));
  }

  /// Moves the sub-issues `ids` together, in the list's order, after the
  /// sub-issue `after` (null: to the top). GitHub gets their moves one
  /// after another, each after the one before it.
  void moveSubIssues(List<String> ids, String? after) {
    final loaded = details.peek();
    if (loaded is! Ready) return;
    if (after != null && ids.contains(after)) return;
    final subs = loaded.details.subIssues;
    final moved = subs.where((s) => ids.contains(s.id)).toList();
    final order = subs.where((s) => !ids.contains(s.id)).toList();
    if (moved.isEmpty) return;
    var to = 0;
    if (after != null) {
      final i = order.indexWhere((s) => s.id == after);
      if (i < 0) return;
      to = i + 1;
    }
    // GitHub takes the one it follows, or at the top the one it precedes.
    final steps = <(String, String?, String?)>[];
    var previous = after;
    final firstAfter = order.firstOrNull?.id;
    for (final sub in moved) {
      steps.add((sub.id, previous, previous == null ? firstAfter : null));
      previous = sub.id;
    }
    order.insertAll(to, moved);
    _update((d) => d.copyWith(subIssues: order));
    _send('move the sub-issue', (t, issue) async {
      for (final (id, after, before) in steps) {
        await details_api.reprioritizeSubIssue(
          t,
          issue.contentId,
          id,
          afterId: after,
          beforeId: before,
        );
      }
    });
  }

  /// Opens an issue titled `title` in the shown issue's repository and
  /// makes it a sub-issue (it stays off the board).
  Future<void> addSubIssue(String title) async {
    title = title.trim();
    final issue = subject();
    final t = token;
    final shown = open.peek();
    if (issue == null || t == null || shown == null) return;
    if (title.isEmpty || issue.kind != ItemKind.issue || issue.pending) return;
    final repository = issue.repository;
    try {
      final created = await api.createIssue(t, repository.id, title);
      await details_api.addSubIssue(t, issue.contentId, created.id);
      if (_showing(shown)) {
        _update(
          (d) => d.copyWith(
            subIssues: [
              ...d.subIssues,
              SubIssue(
                id: created.id,
                title: title,
                url: created.url,
                state: 'OPEN',
                repository: repository,
              ),
            ],
          ),
        );
      }
    } on GitHubError catch (e) {
      repositories.fail('Could not add the sub-issue "$title": $e');
    }
  }
}

/// The board card of the issue `contentId`, if it is on a board.
IssueId? _cardOf(String contentId) =>
    issues.list.peek().where((i) => i.contentId == contentId).firstOrNull?.id;
