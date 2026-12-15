/// The repositories the user added, each with its GitDash Project: the
/// sidebar's boards.
///
/// The user adds repositories from every one they can reach (theirs, their
/// collaborations, their organizations'). Adding one makes it a personal
/// GitHub Project titled `{repo name} - GitDash` (or finds the one made
/// before), whose Status options are the board's columns. The added
/// repositories, their Projects and the favorites are kept on the device
/// (`store.dart`).
library;

import 'dart:developer' as developer;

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

  factory Repository.fromSaved(store.SavedRepository saved) => Repository(
    id: RepoId.of(saved.nameWithOwner),
    name: saved.nameWithOwner.split('/').last,
    nameWithOwner: saved.nameWithOwner,
    repositoryId: saved.repositoryId,
    projectId: saved.projectId,
    favorite: saved.favorite,
    label: saved.label,
  );

  final RepoId id;

  /// Its name on GitHub, without the owner.
  final String name;

  /// The name it was given in GitDash, if it was renamed.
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

  store.SavedRepository toSaved() => store.SavedRepository(
    nameWithOwner: nameWithOwner,
    repositoryId: repositoryId,
    projectId: projectId,
    favorite: favorite,
    label: label,
  );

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
  Repositories._()
    : list = signal([
        for (final saved in store.load().repositories)
          Repository.fromSaved(saved),
      ]);

  /// The added repositories, in the sidebar's order (added last at the end;
  /// dragged to reorder). Favorites show in this order too.
  final Signal<List<Repository>> list;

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

  Repository? find(RepoId id) =>
      list.value.where((r) => r.id == id).firstOrNull;

  Repository? _peek(RepoId id) =>
      list.peek().where((r) => r.id == id).firstOrNull;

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

  void _save() {
    final saved = [for (final r in list.peek()) r.toSaved()];
    store.update((s) => s.repositories = saved);
  }

  void _update(RepoId id, Repository Function(Repository) f) {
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
      final added = Repository.fromSaved(
        store.SavedRepository(
          nameWithOwner: repository.nameWithOwner,
          repositoryId: repository.id,
          projectId: project.id,
        ),
      );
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

  /// Removes a repository from GitDash (its GitHub Project stays).
  void remove(RepoId id) {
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
  }

  /// Renames a repository in GitDash only (GitHub keeps its name): a blank
  /// name, or its own, gives it its name back.
  void rename(RepoId id, String title) {
    final repo = _peek(id);
    if (repo == null) return;
    title = title.trim();
    final label = title.isEmpty || title == repo.name ? null : title;
    if (label == repo.label) return;
    _update(id, (r) => r.copyWith(label: () => label));
    _save();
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

  /// Fetches every board again.
  void refresh() {
    error.value = null;
    for (final r in list.peek()) {
      refreshOne(r.id);
    }
  }

  /// Fetches a repository's board: its Status options and its issues.
  Future<void> refreshOne(RepoId id) async {
    final t = token;
    final projectId = _peek(id)?.projectId;
    if (t == null || projectId == null) return;
    loading.value = true;
    try {
      final board = await api.projectBoard(t, projectId);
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
