/// The search modal: whether it is open, its query and what matches it.
library;

import 'dart:developer' as developer;

import 'package:signals/signals_flutter.dart';

import 'docs.dart';
import 'issues.dart';
import 'navigation.dart';
import 'repositories.dart';

/// The most results a section lists.
const _maxPerSection = 5;

/// A search result: where pressing it leads.
sealed class SearchResult {
  const SearchResult();

  String get label => switch (this) {
    RepositoryResult(:final name) => name,
    IssueResult(:final title) || DocResult(:final title) => title,
  };
}

class RepositoryResult extends SearchResult {
  const RepositoryResult(this.id, this.name);

  final RepoId id;
  final String name;
}

class IssueResult extends SearchResult {
  const IssueResult(this.repo, this.title);

  final RepoId repo;
  final String title;
}

class DocResult extends SearchResult {
  const DocResult(this.path, this.title);

  final String path;
  final String title;
}

/// What matches a query, by section: its sections in order, with their
/// titles, the empty ones left out.
typedef SearchSections = List<(String, List<SearchResult>)>;

final search = Search._();

class Search {
  Search._();

  final open = signal(false);
  final query = signal('');

  /// The result the keyboard is on, by its place in [all].
  final highlighted = signal(0);

  /// Opens the modal with an empty query.
  void show() {
    setQuery('');
    open.value = true;
  }

  /// Changes the query; the keyboard goes back to the first result.
  void setQuery(String value) => batch(() {
    query.value = value;
    highlighted.value = 0;
  });

  /// Moves the keyboard `by` results (negative is up), wrapping around.
  void moveHighlight(int by) {
    final count = untracked(() => all(results()).length);
    if (count > 0) highlighted.value = (highlighted.peek() + by) % count;
  }

  /// Goes where the highlighted result leads.
  void chooseHighlighted() {
    final results = untracked(() => all(this.results()));
    final i = highlighted.peek();
    if (i < results.length) choose(results[i]);
  }

  void close() => open.value = false;

  /// Every result, in the order the modal lists them.
  static List<SearchResult> all(SearchSections sections) => [
    for (final (_, results) in sections) ...results,
  ];

  /// What matches the query (case-insensitive): repositories by name, issues
  /// and docs by title. With an empty query, the repositories and docs, but
  /// no issues.
  SearchSections results() {
    final q = query.value.trim().toLowerCase();
    bool matches(String s) => s.toLowerCase().contains(q);
    final sections = <(String, List<SearchResult>)>[
      (
        'Repositories',
        [
          for (final r
              in repositories.list.value
                  .where((r) => matches(r.title))
                  .take(_maxPerSection))
            RepositoryResult(r.id, r.title),
        ],
      ),
      (
        'Issues',
        q.isEmpty
            ? const []
            : [
                for (final i
                    in issues.list.value
                        .where((i) => matches(i.title))
                        .take(_maxPerSection))
                  IssueResult(i.repo, i.title),
              ],
      ),
      (
        'Docs',
        [
          for (final d
              in docs.list.value
                  .where((d) => matches(d.title))
                  .take(_maxPerSection))
            DocResult(d.path, d.title),
        ],
      ),
    ];
    return sections.where((s) => s.$2.isNotEmpty).toList();
  }

  /// Goes where `result` leads and closes the modal.
  void choose(SearchResult result) {
    switch (result) {
      case RepositoryResult(id: final repo) || IssueResult(:final repo):
        navigation.selected.value = RepositoryNav(repo);
      // There is no doc view yet.
      case DocResult(:final path):
        developer.log('open doc $path', name: 'gitdash');
    }
    close();
  }
}
