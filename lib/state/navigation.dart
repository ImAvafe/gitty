/// Navigation: what the sidebar has selected and whether it shows.
library;

import 'package:signals/signals_flutter.dart';

import 'repositories.dart';

/// A place the sidebar leads to; the page shows it.
sealed class Nav {
  const Nav();

  /// The repository it shows, if it is one.
  RepoId? get repository => switch (this) {
    FavoriteNav(:final repo) || RepositoryNav(:final repo) => repo,
    _ => null,
  };

  /// Its title: the page's, and the sidebar row's label.
  String get title => switch (this) {
    NewTaskNav() => 'New',
    SearchNav() => 'Search',
    InboxNav() => 'Inbox',
    AssignedNav() => 'Assigned',
    FavoriteNav(:final repo) ||
    RepositoryNav(:final repo) => repositories.name(repo),
  };
}

/// The sidebar's New: it opens the task modal, not a page.
class NewTaskNav extends Nav {
  const NewTaskNav();

  @override
  bool operator ==(Object other) => other is NewTaskNav;

  @override
  int get hashCode => 6;
}

class SearchNav extends Nav {
  const SearchNav();

  @override
  bool operator ==(Object other) => other is SearchNav;

  @override
  int get hashCode => 1;
}

class InboxNav extends Nav {
  const InboxNav();

  @override
  bool operator ==(Object other) => other is InboxNav;

  @override
  int get hashCode => 2;
}

class AssignedNav extends Nav {
  const AssignedNav();

  @override
  bool operator ==(Object other) => other is AssignedNav;

  @override
  int get hashCode => 3;
}

/// A repository, from the Favorites section.
class FavoriteNav extends Nav {
  const FavoriteNav(this.repo);

  final RepoId repo;

  @override
  bool operator ==(Object other) => other is FavoriteNav && other.repo == repo;

  @override
  int get hashCode => Object.hash(4, repo);
}

/// A repository, from the Repositories section.
class RepositoryNav extends Nav {
  const RepositoryNav(this.repo);

  final RepoId repo;

  @override
  bool operator ==(Object other) =>
      other is RepositoryNav && other.repo == repo;

  @override
  int get hashCode => Object.hash(5, repo);
}

final navigation = Navigation._();

class Navigation {
  Navigation._()
    : selected = signal(switch (repositories.favorites().firstOrNull) {
        final first? => FavoriteNav(first.id),
        null => const AssignedNav(),
      });

  /// The selected place.
  final Signal<Nav> selected;

  /// Whether the sidebar shows (its toggle hides it).
  final sidebarOpen = signal(true);
}
