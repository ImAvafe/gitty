/// The search modal: whether it is open, its query and what matches it.
library;

import 'dart:async';

import 'package:signals/signals_flutter.dart';

import '../github/api.dart' as api;
import '../github/graphql.dart';

import 'docs.dart';
import 'issue_view.dart';
import 'issues.dart';
import 'navigation.dart';
import 'repositories.dart';
import 'user.dart';

/// The most results a section lists.
const _maxPerSection = 5;

/// How long typing rests before GitHub is asked.
const _debounce = Duration(milliseconds: 300);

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
  const IssueResult(this.itemId, this.repo, this.title, this.status);

  /// Its Project item's node id.
  final String itemId;
  final RepoId repo;
  final String title;
  final StatusKind status;
}

class DocResult extends SearchResult {
  const DocResult(this.doc);

  final Doc doc;

  String get title => doc.title;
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

  /// The items GitHub found, by board; kept while the next are fetched.
  final found = signal<Map<RepoId, List<api.Item>>>(const {});

  /// Whether GitHub is being asked.
  final searching = signal(false);

  Timer? _timer;

  /// Which request is the latest; answers to earlier ones are dropped.
  var _request = 0;

  /// Asks GitHub for the items matching `text` on the Inbox's and the added
  /// repositories' Projects.
  Future<Map<RepoId, List<api.Item>>> Function(String text) fetch = _github;

  static Future<Map<RepoId, List<api.Item>>> _github(String text) async {
    final t = token;
    if (t == null) return const {};
    final boards = untracked(
      () => {
        for (final r in [?repositories.inbox.value, ...repositories.list.value])
          if (r.projectId case final project?) project: r.id,
      },
    );
    final items = await api.searchItems(t, boards.keys.toList(), text);
    return {
      for (final MapEntry(key: project, value: list) in items.entries)
        boards[project]!: list,
    };
  }

  Future<void> _search(String text, int request) async {
    try {
      final items = await fetch(text);
      if (request != _request) return;
      batch(() {
        found.value = items;
        searching.value = false;
      });
    } on GitHubError catch (e) {
      if (request != _request) return;
      searching.value = false;
      repositories.fail('Could not search GitHub: $e');
    }
  }

  /// Opens the modal with an empty query.
  void show() {
    setQuery('');
    open.value = true;
  }

  /// Changes the query; the keyboard goes back to the first result.
  void setQuery(String value) => batch(() {
    final text = value.trim();
    final changed = text != query.peek().trim();
    query.value = value;
    highlighted.value = 0;
    if (text.isEmpty) {
      _cancel();
      found.value = const {};
    } else if (changed) {
      _cancel();
      searching.value = true;
      final request = _request;
      _timer = Timer(_debounce, () => _search(text, request));
    }
  });

  void _cancel() {
    _timer?.cancel();
    _request++;
    searching.value = false;
  }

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

  void close() {
    _cancel();
    open.value = false;
  }

  /// Every result, in the order the modal lists them.
  static List<SearchResult> all(SearchSections sections) => [
    for (final (_, results) in sections) ...results,
  ];

  /// What matches the query: repositories by name and docs by title
  /// (case-insensitive), and the tasks GitHub found, a section per board.
  /// With an empty query, the repositories and docs, but no tasks.
  SearchSections results() {
    final q = query.value.trim().toLowerCase();
    bool matches(String s) => s.toLowerCase().contains(q);
    final sections = <(String, List<SearchResult>)>[
      (
        'Projects',
        [
          for (final r
              in repositories.list.value
                  .where((r) => matches(r.title))
                  .take(_maxPerSection))
            RepositoryResult(r.id, r.title),
        ],
      ),
    ];
    // Tasks, a section per board, each by status.
    if (q.isNotEmpty) {
      for (final board in [
        ?repositories.inbox.value,
        ...repositories.list.value,
      ]) {
        final items = [
          for (final i in found.value[board.id] ?? const <api.Item>[])
            (i, StatusKind.of(i.status ?? noStatus)),
        ]..sort((a, b) => a.$2.index.compareTo(b.$2.index));
        if (items.isEmpty) continue;
        sections.add((
          board.title,
          [
            for (final (i, kind) in items.take(_maxPerSection))
              IssueResult(i.id, board.id, i.title, kind),
          ],
        ));
      }
    }
    sections.add((
      'Docs',
      [
        for (final d
            in docs.list.value
                .where((d) => matches(d.title))
                .take(_maxPerSection))
          DocResult(d),
      ],
    ));
    return sections.where((s) => s.$2.isNotEmpty).toList();
  }

  /// Goes where `result` leads and closes the modal.
  void choose(SearchResult result) {
    switch (result) {
      case RepositoryResult(id: final repo):
        navigation.selected.value = RepositoryNav(repo);
      case IssueResult(:final itemId, :final repo):
        navigation.selected.value = repo == RepoId.inbox
            ? const InboxNav()
            : RepositoryNav(repo);
        _openItem(repo, itemId);
      case DocResult(:final doc):
        navigation.selected.value = RepositoryNav(doc.repo);
        docs.open(doc);
    }
    close();
  }

  /// Opens the task of `itemId`, fetching its board first if it isn't on it
  /// yet (made on GitHub since).
  Future<void> _openItem(RepoId repo, String itemId) async {
    IssueId? find() => issues.list
        .peek()
        .where((i) => i.repo == repo && i.itemId == itemId)
        .firstOrNull
        ?.id;
    var id = find();
    if (id == null) {
      await repositories.refreshOne(repo);
      id = find();
    }
    if (id != null) issueView.show(id);
  }
}
