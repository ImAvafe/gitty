/// Docs: the Markdown files on a repository's default branch. The docs
/// sidebar lists them as a tree; opening one shows it in place of the
/// board, rendered, or as its source to edit (the toggle or Command-E
/// switches). The source is the file's text as it is, so a commit changes
/// only what was edited. Save (or Command-S) asks for a commit message,
/// then commits the doc to the branch.
library;

import 'package:code_forge/code_forge.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:signals/signals_flutter.dart';

import '../github/docs.dart' as api;
import '../ui/confirm_modal.dart' show confirm;
import 'navigation.dart';
import 'repositories.dart';
import 'user.dart';

/// A doc: a Markdown file in an added repository.
class Doc {
  const Doc({required this.repo, required this.path});

  final RepoId repo;

  /// The file, from the repository's root.
  final String path;

  /// Its file name.
  String get name => path.split('/').last;

  /// Its file name without the extension: how search lists it.
  String get title {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  @override
  bool operator ==(Object other) =>
      other is Doc && other.repo == repo && other.path == path;

  @override
  int get hashCode => Object.hash(repo, path);
}

/// A repository's docs, as far as they have loaded.
sealed class DocsLoad {
  const DocsLoad();
}

class DocsLoading extends DocsLoad {
  const DocsLoading();
}

class DocsLoaded extends DocsLoad {
  const DocsLoaded(this.tree);

  final api.DocsTree tree;
}

class DocsFailed extends DocsLoad {
  const DocsFailed(this.message);

  final String message;
}

/// The open doc: loading, or read with its source to edit.
class OpenDoc {
  OpenDoc(this.doc);

  final Doc doc;

  /// Why it couldn't be read, if it couldn't.
  String? error;

  /// The branch it was read from.
  String? branch;

  /// The text last read or committed.
  String? saved;

  /// The commit the branch was at when [saved] was read or committed.
  String? headOid;

  /// Holds the doc's source while it is edited; null while it loads.
  CodeForgeController? source;
}

/// A commit waiting on its message, in the commit prompt.
class PendingCommit {
  const PendingCommit({required this.doc, required this.branch});

  final Doc doc;
  final String branch;
}

final docs = Docs._();

class Docs {
  Docs._();

  /// Whether the docs sidebar shows (on a repository's page).
  final sidebarOpen = signal(true);

  /// Each repository's docs, once asked for.
  final trees = signal<Map<RepoId, DocsLoad>>(const {});

  /// Every loaded doc, for search.
  late final list = computed(
    () => [
      for (final MapEntry(key: repo, value: load) in trees.value.entries)
        if (load case DocsLoaded(:final tree))
          for (final path in tree.paths) Doc(repo: repo, path: path),
    ],
  );

  /// The open doc, if one is.
  final opened = signal<OpenDoc?>(null);

  /// Bumped when [opened] changes inside (it loads, it commits).
  final _revision = signal(0);

  /// Whether the open doc has edits not committed yet.
  final dirty = signal(false);

  /// Whether a commit is on its way to GitHub.
  final saving = signal(false);

  /// The commit the prompt asks a message for, while it is open.
  final pendingCommit = signal<PendingCommit?>(null);

  /// The open doc, if it is in the repository the page shows (tracked).
  OpenDoc? shown() {
    _revision.value;
    final open = opened.value;
    final repo = navigation.selected.value.repository;
    return open != null && open.doc.repo == repo ? open : null;
  }

  /// Loads `repo`'s docs, unless they are loaded or loading; `force` loads
  /// them again.
  Future<void> load(RepoId repo, {bool force = false}) async {
    final current = trees.peek()[repo];
    if (!force && (current is DocsLoaded || current is DocsLoading)) return;
    final repository = repositories.find(repo);
    final t = token;
    if (repository == null || t == null) return;
    _setTree(repo, const DocsLoading());
    try {
      final tree = await api.docsTree(t, repository.nameWithOwner);
      _setTree(repo, DocsLoaded(tree));
    } catch (error) {
      _setTree(repo, DocsFailed('$error'));
    }
  }

  void _setTree(RepoId repo, DocsLoad load) =>
      trees.value = {...trees.peek(), repo: load};

  /// Opens `doc` in place of its repository's board, asking first if that
  /// would drop edits to the open one.
  void open(Doc doc) {
    final current = opened.peek();
    if (current?.doc == doc) return;
    if (current != null && dirty.peek()) {
      confirm(
        title: 'Discard changes to ${current.doc.name}?',
        message: "Your edits haven't been committed.",
        action: 'Discard',
        onConfirm: () => _open(doc),
      );
    } else {
      _open(doc);
    }
  }

  Future<void> _open(Doc doc) async {
    final open = OpenDoc(doc);
    final previous = opened.peek();
    batch(() {
      opened.value = open;
      dirty.value = false;
      editing.value = false;
    });
    _dispose(previous);
    await _read(open);
  }

  /// Reads `open`'s doc from GitHub.
  Future<void> _read(OpenDoc open) async {
    final repository = repositories.find(open.doc.repo);
    final t = token;
    if (repository == null || t == null) return;
    var branch = switch (trees.peek()[open.doc.repo]) {
      DocsLoaded(:final tree) => tree.branch,
      _ => null,
    };
    try {
      if (branch == null) {
        await load(open.doc.repo, force: true);
        branch = switch (trees.peek()[open.doc.repo]) {
          DocsLoaded(:final tree) => tree.branch,
          _ => throw StateError("Couldn't find the default branch"),
        };
      }
      final file = await api.docFile(
        t,
        repository.nameWithOwner,
        branch,
        open.doc.path,
      );
      open
        ..branch = branch
        ..saved = file.text
        ..headOid = file.headOid
        ..error = null
        ..source = (CodeForgeController()
          ..text = file.text
          ..addListener(edited));
    } catch (error) {
      open.error = '$error';
    }
    _changed(open);
  }

  void _changed(OpenDoc open) {
    if (opened.peek() == open) _revision.value++;
  }

  /// Closes the open doc (back to the board), asking first if that would
  /// drop edits.
  void close() {
    if (dirty.peek()) {
      final open = opened.peek();
      confirm(
        title: 'Discard changes to ${open?.doc.name}?',
        message: "Your edits haven't been committed.",
        action: 'Discard',
        onConfirm: _close,
      );
    } else {
      _close();
    }
  }

  void _close() {
    final previous = opened.peek();
    batch(() {
      opened.value = null;
      dirty.value = false;
    });
    _dispose(previous);
  }

  /// Lets go of a doc no longer open, once the page has let go of it.
  void _dispose(OpenDoc? doc) {
    final source = doc?.source;
    if (source == null) return;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) => source.dispose())
      ..scheduleFrame();
  }

  /// The open doc was edited: whether it differs from what was read.
  void edited() {
    final open = opened.peek();
    final source = open?.source;
    if (open == null || source == null) return;
    dirty.value = source.text != open.saved;
  }

  /// Whether the open doc shows its source to edit, else rendered.
  final editing = signal(false);

  /// The toggle and Command-E: between the rendered doc and its source.
  /// Returns whether a doc is shown to toggle.
  bool toggleEditing() {
    if (untracked(shown) == null) return false;
    editing.value = !editing.peek();
    return true;
  }

  /// Save and Command-S: asks for a commit message, if the shown doc has
  /// edits. Returns whether there was one to save.
  bool requestSave() {
    final open = untracked(shown);
    if (open == null || !dirty.peek() || saving.peek()) return false;
    final branch = open.branch;
    if (branch == null) return false;
    pendingCommit.value = PendingCommit(doc: open.doc, branch: branch);
    return true;
  }

  void cancelCommit() => pendingCommit.value = null;

  /// Commits the open doc with `message` (the prompt's Commit).
  Future<void> commit(String message) async {
    final pending = pendingCommit.peek();
    pendingCommit.value = null;
    final open = opened.peek();
    final source = open?.source;
    final repository = open == null ? null : repositories.find(open.doc.repo);
    final t = token;
    if (pending == null ||
        open == null ||
        open.doc != pending.doc ||
        source == null ||
        repository == null ||
        t == null) {
      return;
    }
    final text = source.text;
    final headline = message.trim().isEmpty
        ? 'Update ${open.doc.path}'
        : message.trim();
    saving.value = true;
    try {
      final oid = await api.commitDoc(
        t,
        nameWithOwner: repository.nameWithOwner,
        branch: pending.branch,
        expectedHeadOid: open.headOid!,
        path: open.doc.path,
        text: text,
        message: headline,
      );
      open
        ..saved = text
        ..headOid = oid;
      // Edits made while it was on its way stay unsaved.
      if (opened.peek() == open) edited();
      _changed(open);
    } catch (error) {
      repositories.fail('Could not commit ${open.doc.name}: $error');
    } finally {
      saving.value = false;
    }
  }
}
