/// The repositories the user added, each with its GitDash Project: the
/// sidebar's boards.
///
/// The user adds repositories from every one they can reach (theirs, their
/// collaborations, their organizations'). Adding one makes it a GitHub
/// Project titled with the repository's name (or finds the one made before),
/// whose Status options are the board's columns. GitHub is where the boards
/// are: a Project whose short description is `GitDash board for
/// owner/name` is one (`api.gitdashProjects`), what GitDash calls it is its
/// title, renaming it renames the Project, and removing it closes the
/// Project. Only their order and the favorites, which GitHub can't keep,
/// are kept on the device (`store.dart`).
library;

import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:signals/signals_flutter.dart';

import '../github/api.dart' as api;
import '../github/graphql.dart';
import 'issues.dart';
import 'navigation.dart';
import 'store.dart' as store;
import 'user.dart';

/// A repository's id in [Repositories], the same for a repository however
/// often it is fetched again.
extension type const RepoId(int value) implements Object {
  static final _ids = <String, int>{};

  /// The id of the repository `nameWithOwner`.
  static RepoId of(String nameWithOwner) =>
      RepoId(_ids.putIfAbsent(nameWithOwner, () => _ids.length));

  /// The Inbox's: no repository is named this.
  static final inbox = RepoId.of(':inbox');
}

/// An added repository and its board.
class Repository {
  const Repository({
    required this.id,
    required this.name,
    required this.nameWithOwner,
    required this.repositoryId,
    required this.projectId,
    required this.favorite,
    this.label,
    this.statusField,
    this.statuses = const [],
  });

  /// The Inbox: the Project `projectId`, linked to no repository.
  factory Repository.inbox(String projectId) => Repository(
    id: RepoId.inbox,
    name: 'Inbox',
    nameWithOwner: '',
    repositoryId: '',
    projectId: projectId,
    favorite: false,
  );

  /// The board of `project`.
  factory Repository.of(api.GitdashProject project, {bool favorite = false}) {
    final name = project.nameWithOwner.split('/').last;
    final shown = project.title.trim();
    return Repository(
      id: RepoId.of(project.nameWithOwner),
      name: name,
      nameWithOwner: project.nameWithOwner,
      repositoryId: project.repositoryId ?? '',
      projectId: project.id,
      favorite: favorite,
      label: shown.isEmpty || shown == name ? null : shown,
    );
  }

  final RepoId id;

  /// Whether it is the Inbox: its items are drafts.
  bool get isInbox => id == RepoId.inbox;

  /// Its name on GitHub, without the owner.
  final String name;

  /// The name it was given, if it was renamed: its Project's title, when
  /// that is not the repository's name.
  final String? label;

  /// What the sidebar, its page and the Assigned list call it: its label,
  /// else its name.
  String get title => label ?? name;

  /// `owner/name`.
  final String nameWithOwner;

  /// The repository's node id.
  final String repositoryId;

  /// Its GitDash Project's node id; null if it has none (it was deleted on
  /// GitHub).
  final String? projectId;
  final bool favorite;

  /// The Project's Status field's node id.
  final String? statusField;

  /// The Status field's options: the board's columns, in order.
  final List<api.StatusOption> statuses;

  /// The Status option named `status`, if there is one.
  api.StatusOption? statusOption(String status) =>
      statuses.where((s) => s.name == status).firstOrNull;

  Repository copyWith({
    bool? favorite,
    String? Function()? label,
    String? Function()? projectId,
    String? statusField,
    List<api.StatusOption>? statuses,
  }) => Repository(
    id: id,
    name: name,
    nameWithOwner: nameWithOwner,
    repositoryId: repositoryId,
    projectId: projectId != null ? projectId() : this.projectId,
    favorite: favorite ?? this.favorite,
    label: label != null ? label() : this.label,
    statusField: statusField ?? this.statusField,
    statuses: statuses ?? this.statuses,
  );
}

final repositories = Repositories._();

class Repositories {
  Repositories._();

  /// The added repositories, in the sidebar's order (added last at the end;
  /// dragged to reorder). Favorites show in this order too. Empty until
  /// [refresh] has fetched them.
  final list = signal<List<Repository>>(const []);

  /// Whether [refresh] has fetched them since the app started.
  bool _fetched = false;

  /// The Inbox: the user's Project of drafts, not a repository's (not in
  /// [list]). Null until [refresh] has found or made it.
  final inbox = signal<Repository?>(null);

  /// Every repository the user can add; null until [loadAvailable] has
  /// them.
  final available = signal<List<api.RepositoryRef>?>(null);

  /// The repository being added (`owner/name`): its Project is being made.
  final adding = signal<String?>(null);

  /// Whether the add-repository modal is open.
  final pickerOpen = signal(false);

  /// Whether boards are being fetched.
  final loading = signal(false);

  /// Why the last fetch or change failed, if it did; the page shows it.
  final error = signal<String?>(null);

  List<Repository> favorites() => list.value.where((r) => r.favorite).toList();

  /// The rows Command-1 to 9 go to, in order: the favorites (under
  /// Favorites), then the other boards (under Projects).
  List<Nav> shortcutOrder() => [
    for (final r in list.peek())
      if (r.favorite) FavoriteNav(r.id),
    for (final r in list.peek())
      if (!r.favorite) RepositoryNav(r.id),
  ];

  /// The board `id`: an added repository's, or the Inbox.
  Repository? find(RepoId id) => id == RepoId.inbox
      ? inbox.value
      : list.value.where((r) => r.id == id).firstOrNull;

  Repository? _peek(RepoId id) => id == RepoId.inbox
      ? inbox.peek()
      : list.peek().where((r) => r.id == id).firstOrNull;

  /// What GitDash calls it (its [Repository.title]), empty if there is no
  /// such repository.
  String name(RepoId id) => find(id)?.title ?? '';

  /// Whether `nameWithOwner` is added.
  bool isAdded(String nameWithOwner) =>
      list.value.any((r) => r.nameWithOwner == nameWithOwner);

  /// Shows `message` on the page until the next fetch or change.
  void fail(String message) {
    developer.log(message, name: 'gitdash');
    error.value = message;
  }

  /// Keeps the boards' order and the favorites. Boards not yet marked on
  /// GitHub (`store.SavedBoard.unmarked`) stay as they were saved.
  void _save() {
    store.update((saved) {
      final unmarked = [
        for (final b in saved.boards)
          if (b.unmarked != null) b,
      ];
      saved.boards = [
        for (final r in list.peek())
          if (r.projectId case final project?)
            store.SavedBoard(projectId: project, favorite: r.favorite),
        for (final b in unmarked)
          if (!list.peek().any((r) => r.projectId == b.projectId)) b,
      ];
    });
  }

  void _update(RepoId id, Repository Function(Repository) f) {
    if (id == RepoId.inbox) {
      if (inbox.peek() case final board?) inbox.value = f(board);
      return;
    }
    list.value = [for (final r in list.peek()) r.id == id ? f(r) : r];
  }

  /// Moves the repository `id` after `after` (null: to the top) in the
  /// Repositories section.
  void moveRepository(RepoId id, RepoId? after) {
    if (after == id) return;
    final next = [...list.peek()];
    final at = next.indexWhere((r) => r.id == id);
    if (at < 0) return;
    final moved = next.removeAt(at);
    var to = 0;
    if (after != null) {
      final i = next.indexWhere((r) => r.id == after);
      to = i >= 0 ? i + 1 : at;
    }
    next.insert(to, moved);
    list.value = next;
    _save();
  }

  /// Moves the favorite `id` after the favorite `after` (null: to the top
  /// of Favorites). Favorites follow the Repositories order, so it moves
  /// there: right after `after`, or right before the first other favorite.
  void moveFavorite(RepoId id, RepoId? after) {
    if (after != null) return moveRepository(id, after);
    final others = list.peek().where((r) => r.id != id).toList();
    final first = others.indexWhere((r) => r.favorite);
    if (first < 0) return;
    moveRepository(id, first == 0 ? null : others[first - 1].id);
  }

  /// Opens the add-repository modal, with a fresh list of repositories.
  void showPicker() {
    pickerOpen.value = true;
    loadAvailable();
  }

  void hidePicker() => pickerOpen.value = false;

  /// Fetches every repository the user can add, for the add-repository
  /// modal (again each time it opens: the list changes).
  Future<void> loadAvailable() async {
    final t = token;
    if (t == null) return;
    try {
      available.value = await api.accessibleRepositories(t);
    } on GitHubError catch (e) {
      fail('Could not list repositories: $e');
    }
  }

  /// Adds `repository`: makes its GitDash Project (or finds the one made
  /// before), then shows its board.
  Future<void> add(api.RepositoryRef repository) async {
    final t = token;
    if (t == null) return;
    if (isAdded(repository.nameWithOwner) || adding.peek() != null) return;
    final viewer = userState.id;
    adding.value = repository.nameWithOwner;
    error.value = null;
    try {
      final project = await api.ensureGitdashProject(t, viewer, repository);
      final added = Repository.of(project);
      batch(() {
        list.value = [...list.peek(), added];
        adding.value = null;
        navigation.selected.value = RepositoryNav(added.id);
      });
      _save();
      refreshOne(added.id);
    } on GitHubError catch (e) {
      adding.value = null;
      fail('Could not add ${repository.nameWithOwner}: $e');
    }
  }

  /// Makes a private repository `name` on the user's GitHub account, then
  /// adds it as [add] does.
  Future<void> create(String name) async {
    final t = token;
    if (t == null || adding.peek() != null) return;
    final login = userState.user.peek()?.login ?? '';
    adding.value = '$login/$name';
    error.value = null;
    final api.RepositoryRef repository;
    try {
      repository = await api.createRepository(t, name);
    } on GitHubError catch (e) {
      adding.value = null;
      fail('Could not create $name: $e');
      return;
    }
    available.value = [repository, ...?available.peek()];
    adding.value = null;
    await add(repository);
  }

  /// Removes a repository from GitDash: closes its GitHub Project (adding
  /// it again reopens it). If GitHub refuses, it comes back.
  Future<void> remove(RepoId id) async {
    final at = list.peek().indexWhere((r) => r.id == id);
    if (at < 0) return;
    final repo = list.peek()[at];
    final removedIssues = issues.list.peek().where((i) => i.repo == id);
    batch(() {
      list.value = list.peek().where((r) => r.id != id).toList();
      issues.list.value = issues.list
          .peek()
          .where((i) => i.repo != id)
          .toList();
      if (navigation.selected.peek().repository == id) {
        navigation.selected.value = const AssignedNav();
      }
    });
    _save();
    // One whose Project was deleted has none to close.
    final t = token;
    final project = repo.projectId;
    if (t == null || project == null) return;
    final kept = removedIssues.toList();
    try {
      await api.updateProject(t, project, closed: true);
    } on GitHubError catch (e) {
      batch(() {
        final next = [...list.peek()];
        next.insert(at.clamp(0, next.length), repo);
        list.value = next;
        issues.list.value = [...issues.list.peek(), ...kept];
      });
      _save();
      fail('Could not remove ${repo.title}: $e');
    }
  }

  /// Renames a board: retitles its GitHub Project `title` (the repository
  /// keeps its name). A blank name, or the repository's, gives
  /// it the repository's name back. If GitHub refuses, it keeps its old
  /// one.
  Future<void> rename(RepoId id, String title) async {
    final repo = _peek(id);
    if (repo == null) return;
    title = title.trim();
    final label = title.isEmpty || title == repo.name ? null : title;
    if (label == repo.label) return;
    _update(id, (r) => r.copyWith(label: () => label));
    final t = token;
    final project = repo.projectId;
    if (t == null || project == null) return;
    try {
      await api.updateProject(t, project, title: label ?? repo.name);
    } on GitHubError catch (e) {
      _update(id, (r) => r.copyWith(label: () => repo.label));
      fail('Could not rename ${repo.title}: $e');
    }
  }

  /// Stars or unstars a repository: favorites show under Favorites.
  void toggleFavorite(RepoId id) {
    _update(id, (r) => r.copyWith(favorite: !r.favorite));
    // A favorite's row left the Favorites section: show it under
    // Repositories.
    if (navigation.selected.peek() == FavoriteNav(id) &&
        !(_peek(id)?.favorite ?? false)) {
      navigation.selected.value = RepositoryNav(id);
    }
    _save();
  }

  /// Fetches which boards are added from GitHub, then every board. Those
  /// saved on the device keep their order and favorites; others follow,
  /// by name. The first time, the first favorite is selected.
  Future<void> refresh() async {
    final t = token;
    if (t == null) return;
    error.value = null;
    loading.value = true;
    final List<api.GitdashProject> found;
    String? inboxProject;
    try {
      await _mark(t);
      found = await api.gitdashProjects(t, userState.id);
      inboxProject = await _ensureInbox(t);
    } on GitHubError catch (e) {
      batch(() {
        loading.value = false;
        fail('Could not list projects: $e');
      });
      return;
    }
    final saved = store.load().boards;
    int place(api.GitdashProject p) {
      final at = saved.indexWhere((b) => b.projectId == p.id);
      return at < 0 ? saved.length : at;
    }

    found.sort((a, b) {
      final byPlace = place(a).compareTo(place(b));
      if (byPlace != 0) return byPlace;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    final first = !_fetched;
    _fetched = true;
    batch(() {
      loading.value = false;
      final before = {for (final r in list.peek()) r.id: r};
      list.value = [
        for (final project in found) _board(project, saved, before),
      ];
      inbox.value = switch (inboxProject) {
        final project? => _inbox(project),
        null => null,
      };
      final ids = {
        for (final r in list.peek()) r.id,
        if (inbox.peek() != null) RepoId.inbox,
      };
      issues.list.value = issues.list
          .peek()
          .where((i) => ids.contains(i.repo))
          .toList();
      final selected = navigation.selected.peek();
      if (selected.repository case final repo? when !ids.contains(repo)) {
        navigation.selected.value = const AssignedNav();
      }
      if (first && navigation.selected.peek() == const AssignedNav()) {
        if (favorites().firstOrNull case final favorite?) {
          navigation.selected.value = FavoriteNav(favorite.id);
        }
      }
    });
    _save();
    if (inbox.peek() != null) refreshOne(RepoId.inbox);
    for (final r in list.peek()) {
      refreshOne(r.id);
    }
  }

  /// Finds or makes the Inbox's Project; null if GitHub refuses (the
  /// boards still show, and the error does).
  Future<String?> _ensureInbox(String token) async {
    try {
      return await api.ensureInbox(token, userState.id);
    } on GitHubError catch (e) {
      fail('Could not set up the Inbox: $e');
      return null;
    }
  }

  /// The Inbox of `project`, with the sections fetched before (until it is
  /// fetched again).
  Repository _inbox(String project) {
    final board = Repository.inbox(project);
    final old = inbox.peek();
    if (old == null || old.projectId != project) return board;
    return board.copyWith(statusField: old.statusField, statuses: old.statuses);
  }

  /// The board of `project`, a favorite if it is `saved` as one, with the
  /// columns fetched `before` (until it is fetched again).
  static Repository _board(
    api.GitdashProject project,
    List<store.SavedBoard> saved,
    Map<RepoId, Repository> before,
  ) {
    final favorite = saved.any((b) => b.projectId == project.id && b.favorite);
    final board = Repository.of(project, favorite: favorite);
    final old = before[board.id];
    if (old == null) return board;
    return board.copyWith(statusField: old.statusField, statuses: old.statuses);
  }

  /// Marks the boards saved on the device before boards were on GitHub:
  /// their Projects get GitDash's short description, and are titled the
  /// name each was given in GitDash, else the repository's name (no longer
  /// `{repo name} - GitDash`). One GitHub refuses stays
  /// saved as it was, for next time.
  Future<void> _mark(String token) async {
    final unmarked = [
      for (final b in store.load().boards)
        if (b.unmarked case final u?) (b.projectId, u),
    ];
    for (final (project, u) in unmarked) {
      try {
        await api.updateProject(
          token,
          project,
          shortDescription: api.gitdashDescription(u.nameWithOwner),
          title: u.label ?? u.nameWithOwner.split('/').last,
        );
      } on GitHubError catch (e) {
        developer.log('${u.nameWithOwner}: not marked: $e', name: 'gitdash');
        continue;
      }
      store.update((saved) {
        saved.boards = [
          for (final b in saved.boards)
            b.projectId == project
                ? store.SavedBoard(projectId: project, favorite: b.favorite)
                : b,
        ];
      });
    }
  }

  /// The boards being fetched, and those to fetch again after.
  final _fetching = <RepoId>{};
  final _again = <RepoId>{};

  /// Fetches what `nav` shows anew, what was fetched before showing until
  /// it comes.
  void refreshShown(Nav nav) {
    final ids = switch (nav) {
      InboxNav() => [RepoId.inbox],
      AssignedNav() => [for (final r in list.peek()) r.id],
      _ => [?nav.repository],
    };
    ids.forEach(refreshOne);
  }

  /// Fetches a repository's board: its Status options and its issues.
  Future<void> refreshOne(RepoId id) async {
    if (!_fetching.add(id)) {
      _again.add(id);
      return;
    }
    try {
      do {
        _again.remove(id);
        await _fetchBoard(id);
      } while (_again.contains(id));
    } finally {
      _fetching.remove(id);
    }
  }

  List<Issue> _issuesOf(RepoId id) => [
    for (final i in issues.list.peek())
      if (i.repo == id) i,
  ];

  Future<void> _fetchBoard(RepoId id) async {
    final t = token;
    final projectId = _peek(id)?.projectId;
    if (t == null || projectId == null) return;
    loading.value = true;
    final before = _issuesOf(id);
    try {
      final board = await api.projectBoard(t, projectId);
      // Changed here meanwhile: what came may be from before the change.
      if (board != null && !listEquals(before, _issuesOf(id))) {
        loading.value = false;
        _again.add(id);
        return;
      }
      batch(() {
        loading.value = false;
        if (board != null) {
          _update(
            id,
            (r) => r.copyWith(
              statusField: board.statusField,
              statuses: board.statuses,
            ),
          );
          issues.setBoard(id, board.items);
        } else {
          // The Project was deleted: the board offers to remove it.
          _update(id, (r) => r.copyWith(projectId: () => null));
        }
      });
      if (board == null) _save();
    } on GitHubError catch (e) {
      batch(() {
        loading.value = false;
        fail('Could not load ${_peek(id)?.title ?? ''}: $e');
      });
    }
  }
}
