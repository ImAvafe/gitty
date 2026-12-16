/// Docs: the Markdown files on a repository's default branch. The docs
/// sidebar lists them as a tree; opening one shows it in place of the
/// board, rendered, or as its source to edit (the toggle or Command-E
/// switches). The source is the file's text as it is, so a commit changes
/// only what was edited. Save (or Command-S) asks for a commit message,
/// then commits the doc to the branch.
library;

import 'dart:async';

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

  /// Folders made here with no file yet: git keeps none, so they last until
  /// a doc is made in them, or the app closes.
  final newFolders = signal<Map<RepoId, Set<String>>>(const {});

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

  /// The trees being fetched.
  final _loading = <RepoId, Future<void>>{};

  /// The docs made here whose commit is still on its way: each completes
  /// when GitHub has answered.
  final _creating = <Doc, Future<void>>{};

  /// Commits an empty doc at `path` on `branch`: the new commit's oid.
  /// Replaced in tests.
  Future<String> Function(Repository repository, String branch, String path)
  commitNew = _commitNew;

  static Future<String> _commitNew(
    Repository repository,
    String branch,
    String path,
  ) async {
    final t = token;
    if (t == null) throw StateError('Signed out');
    return api.commitFiles(
      t,
      nameWithOwner: repository.nameWithOwner,
      branch: branch,
      expectedHeadOid: await api.branchHead(
        t,
        repository.nameWithOwner,
        branch,
      ),
      additions: {path: ''},
      message: 'Create $path',
    );
  }

  /// Each doc's text as last read or committed.
  final _files = <Doc, ({String branch, String text, String headOid})>{};

  /// Drops what was fetched (signing out).
  void forget() {
    _files.clear();
    trees.value = const {};
    newFolders.value = const {};
  }

  /// Fetches `repo`'s docs (anew, those fetched before showing until they
  /// come).
  Future<void> load(RepoId repo) =>
      _loading[repo] ??= _load(repo).whenComplete(() {
        // Not returned: it is this very future, which would wait on itself.
        _loading.remove(repo);
      });

  Future<void> _load(RepoId repo) async {
    final repository = repositories.find(repo);
    final t = token;
    if (repository == null || t == null) return;
    final had = trees.peek()[repo] is DocsLoaded;
    if (!had) _setTree(repo, const DocsLoading());
    try {
      var tree = await api.docsTree(t, repository.nameWithOwner);
      // Those on their way to GitHub stay listed.
      for (final doc in _creating.keys) {
        if (doc.repo == repo && !tree.paths.contains(doc.path)) {
          tree = _with(tree, doc.path);
        }
      }
      _setTree(repo, DocsLoaded(tree));
    } catch (error) {
      if (had) {
        repositories.fail("Could not load the docs: $error");
      } else {
        _setTree(repo, DocsFailed('$error'));
      }
    }
  }

  void _setTree(RepoId repo, DocsLoad load) =>
      trees.value = {...trees.peek(), repo: load};

  /// Shows the folder `path` in `repo`'s tree; see [newFolders].
  void addFolder(RepoId repo, String path) =>
      _setFolders(repo, {...?newFolders.peek()[repo], path});

  void _setFolders(RepoId repo, Set<String> folders) =>
      newFolders.value = {...newFolders.peek(), repo: folders};

  /// Lists an empty doc at `path` and opens it at once, then commits it;
  /// one GitHub refuses is taken back.
  Future<void> create(RepoId repo, String path) async {
    final repository = repositories.find(repo);
    if (repository == null) return;
    if (trees.peek()[repo] is! DocsLoaded) await load(repo);
    final tree = switch (trees.peek()[repo]) {
      DocsLoaded(:final tree) => tree,
      _ => null,
    };
    if (tree == null) {
      repositories.fail("Could not create $path: couldn't load the docs");
      return;
    }
    if (tree.paths.contains(path) || tree.others.contains(path)) {
      repositories.fail('Could not create $path: it already exists');
      return;
    }
    final doc = Doc(repo: repo, path: path);
    // One commit at a time: each follows the branch's last.
    final earlier = [..._creating.values];
    final done = Completer<void>();
    _creating[doc] = done.future;
    _setTree(repo, DocsLoaded(_with(tree, path)));
    _files[doc] = (branch: tree.branch, text: '', headOid: '');
    open(doc);
    try {
      await Future.wait(earlier);
      final oid = await commitNew(repository, tree.branch, path);
      _files[doc] = (branch: tree.branch, text: '', headOid: oid);
      final current = opened.peek();
      if (current?.doc == doc) current!.headOid = oid;
      // Its folders are on GitHub now.
      _setFolders(repo, {
        for (final f in newFolders.peek()[repo] ?? const <String>{})
          if (!path.startsWith('$f/')) f,
      });
    } catch (error) {
      _files.remove(doc);
      if (trees.peek()[repo] case DocsLoaded(:final tree)) {
        _setTree(repo, DocsLoaded(_without(tree, {path})));
      }
      // What was typed in it stays, to be copied out.
      if (opened.peek()?.doc == doc && !dirty.peek()) _close();
      repositories.fail('Could not create $path: $error');
    } finally {
      _creating.remove(doc);
      done.complete();
    }
  }

  static api.DocsTree _with(api.DocsTree tree, String path) => api.DocsTree(
    branch: tree.branch,
    paths: [...tree.paths, path]
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())),
    others: tree.others,
    truncated: tree.truncated,
  );

  static api.DocsTree _without(api.DocsTree tree, Set<String> paths) =>
      api.DocsTree(
        branch: tree.branch,
        paths: [...tree.paths.where((p) => !paths.contains(p))],
        others: [...tree.others.where((p) => !paths.contains(p))],
        truncated: tree.truncated,
      );

  /// Asks, then deletes the doc `path`, or (`folder`) everything in the
  /// folder `path`, the files the tree doesn't show included.
  Future<void> delete(RepoId repo, String path, {bool folder = false}) async {
    // What is there now, so the prompt names all that goes.
    await Future.wait([..._creating.values]);
    await load(repo);
    final tree = switch (trees.peek()[repo]) {
      DocsLoaded(:final tree) => tree,
      _ => null,
    };
    if (tree == null) return;
    if (folder && tree.truncated) {
      repositories.fail(
        'Could not delete $path: GitHub lists only some of the files in a '
        'repository this large.',
      );
      return;
    }
    bool under(String p) => folder ? p.startsWith('$path/') : p == path;
    final docs = tree.paths.where(under).toList();
    final others = tree.others.where(under).toList();
    void forgetFolders() => _setFolders(repo, {
      for (final f in newFolders.peek()[repo] ?? const <String>{})
        if (!folder || (f != path && !under(f))) f,
    });
    // Only made here: nothing to commit.
    if (docs.isEmpty && others.isEmpty) return forgetFolders();
    final name = path.split('/').last;
    const shown = 5;
    confirm(
      title: 'Delete $name?',
      message: [
        folder
            ? 'Deletes everything in $path from ${tree.branch} on GitHub.'
            : 'Deletes $path from ${tree.branch} on GitHub.',
        if (folder && others.isNotEmpty) ...[
          '\nThis includes ${others.length == 1 ? '1 file' : '${others.length} files'} '
              'besides docs:',
          for (final other in others.take(shown))
            other.substring(path.length + 1),
          if (others.length > shown) 'and ${others.length - shown} more',
        ],
      ].join('\n'),
      onConfirm: () async {
        if (await _delete(repo, path, tree, [...docs, ...others])) {
          forgetFolders();
        }
      },
    );
  }

  Future<bool> _delete(
    RepoId repo,
    String path,
    api.DocsTree tree,
    List<String> files,
  ) async {
    final repository = repositories.find(repo);
    final t = token;
    if (repository == null || t == null) return false;
    try {
      await api.commitFiles(
        t,
        nameWithOwner: repository.nameWithOwner,
        branch: tree.branch,
        expectedHeadOid: await api.branchHead(
          t,
          repository.nameWithOwner,
          tree.branch,
        ),
        deletions: files,
        message: 'Delete $path',
      );
    } catch (error) {
      repositories.fail('Could not delete $path: $error');
      return false;
    }
    final gone = files.toSet();
    _setTree(repo, DocsLoaded(_without(tree, gone)));
    _files.removeWhere((d, _) => d.repo == repo && gone.contains(d.path));
    final current = opened.peek()?.doc;
    if (current?.repo == repo && gone.contains(current?.path)) _close();
    return true;
  }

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
    // Its text as last read shows until it is read again.
    if (_files[doc] case final file?) {
      _show(open, file.branch, file.text, file.headOid);
    }
    batch(() {
      opened.value = open;
      dirty.value = false;
      editing.value = false;
    });
    _dispose(previous?.source);
    await _read(open);
  }

  /// Reads `open`'s doc from GitHub.
  Future<void> _read(OpenDoc open) async {
    // Not on GitHub yet: there is nothing to read.
    if (_creating.containsKey(open.doc)) return;
    final repository = repositories.find(open.doc.repo);
    final t = token;
    if (repository == null || t == null) return;
    var branch = switch (trees.peek()[open.doc.repo]) {
      DocsLoaded(:final tree) => tree.branch,
      _ => null,
    };
    try {
      if (branch == null) {
        await load(open.doc.repo);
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
      final source = open.source;
      // Edits made to the cached text stay, to be committed over the head
      // they were made on.
      if (source != null && source.text != open.saved) return;
      _files[open.doc] = (
        branch: branch,
        text: file.text,
        headOid: file.headOid,
      );
      if (source == null || file.text != open.saved) {
        _show(open, branch, file.text, file.headOid);
        _dispose(source);
      } else {
        open.headOid = file.headOid;
      }
    } catch (error) {
      if (open.source == null) {
        open.error = '$error';
      } else {
        repositories.fail('Could not reload ${open.doc.name}: $error');
      }
    }
    _changed(open);
  }

  void _show(OpenDoc open, String branch, String text, String headOid) {
    open
      ..branch = branch
      ..saved = text
      ..headOid = headOid
      ..error = null
      ..source = (CodeForgeController()
        ..text = text
        ..addListener(edited));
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
    _dispose(previous?.source);
  }

  /// Lets go of a source no longer shown, once the page has let go of it.
  void _dispose(CodeForgeController? source) {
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
      // A new doc is committed first.
      await _creating[open.doc];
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
      _files[open.doc] = (branch: pending.branch, text: text, headOid: oid);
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
