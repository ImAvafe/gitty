/// The docs sidebar, at the window's right on a repository's page: the
/// Markdown files on its default branch, in their folders (every folder,
/// those without any too, though those start closed), with the other files
/// grayed out below. Pressing a folder opens or
/// closes it; pressing a doc opens it in place of the board,
/// another file on GitHub. A right click makes a folder or a doc there, or deletes what was pressed.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../github/docs.dart' show isMarkdown;
import '../github/native.dart' show openUrl;
import '../state/docs.dart';
import '../state/repositories.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'drag.dart';
import 'icon.dart';
import 'menu.dart';
import 'name_modal.dart';

/// The docs sidebar's width, until its edge is dragged.
const docsSidebarWidth = 256.0;

class DocsSidebar extends StatefulWidget {
  const DocsSidebar(this.repo, {super.key});

  final RepoId repo;

  @override
  State<DocsSidebar> createState() => _DocsSidebarState();
}

class _DocsSidebarState extends State<DocsSidebar> {
  /// The folders opened or closed here, by path: the rest are open if they
  /// hold docs.
  final _expanded = <String, bool>{};

  final _menu = MenuController();

  /// What the menu was opened on: a folder or file, or neither.
  ({String path, bool folder})? _target;

  void _openMenu(TapUpDetails press, [String? path, bool folder = false]) {
    _target = path == null ? null : (path: path, folder: folder);
    _menu.open(position: press.globalPosition);
  }

  List<MenuEntry> _entries() {
    final target = _target;
    // New things go in the pressed folder, or beside the pressed file.
    final parts = target?.path.split('/') ?? const <String>[];
    final parent = target == null
        ? ''
        : target.folder
        ? target.path
        : parts.take(parts.length - 1).join('/');
    return [
      MenuItem(
        'New folder',
        icon: Icons.folder,
        onSelect: () => _ask('New folder', parent, 'Folder name', (path) {
          docs.addFolder(widget.repo, path);
        }),
      ),
      MenuItem(
        'New document',
        icon: Icons.document,
        onSelect: () => _ask('New document', parent, 'Document name', (path) {
          docs.create(widget.repo, isMarkdown(path) ? path : '$path.md');
        }),
      ),
      if (target != null) ...[
        const MenuSeparator(),
        MenuItem(
          'Delete',
          icon: Icons.delete,
          destructive: true,
          onSelect: () =>
              docs.delete(widget.repo, target.path, folder: target.folder),
        ),
      ],
    ];
  }

  /// Asks for a name, then runs `make` with its path in `parent`.
  void _ask(
    String title,
    String parent,
    String hint,
    ValueChanged<String> make,
  ) => nameRequest.value = NameRequest(
    title: title,
    message: parent.isEmpty ? "At the repository's root." : 'In $parent.',
    hint: hint,
    onSubmit: (name) {
      final parts = [
        for (final part in name.split('/'))
          if (part.trim() case final p
              when p.isNotEmpty && p != '.' && p != '..')
            p,
      ];
      if (parts.isEmpty) return;
      final path = [if (parent.isNotEmpty) parent, ...parts];
      // The folders it is in open to show it.
      setState(() {
        for (var i = 1; i < path.length; i++) {
          _expanded[path.take(i).join('/')] = true;
        }
      });
      make(path.join('/'));
    },
  );

  @override
  void initState() {
    super.initState();
    // Not while building: loading sets signals.
    Future.microtask(() => docs.load(widget.repo));
  }

  bool _isOpen(_Folder folder) => _expanded[folder.path] ?? folder.hasDocs;

  void _toggle(_Folder folder) =>
      setState(() => _expanded[folder.path] = !_isOpen(folder));

  @override
  Widget build(BuildContext context) => Box(
    style: BoxStyler().color(GD.sidebar()),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitleStrip(),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                SizedBox(
                  height: 36,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Label('Docs', weight: medium, maxLines: 1),
                        ),
                        IconButton(
                          Icons.panelRight,
                          onPress: () => docs.sidebarOpen.value = false,
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onSecondaryTapUp: _openMenu,
                    child: SignalBuilder(
                      builder: (context) => _body(
                        docs.trees.value[widget.repo],
                        docs.newFolders.value[widget.repo] ?? const {},
                        docs.shown()?.doc,
                      ),
                    ),
                  ),
                ),
                // Anchors nothing: the menu opens at the press.
                Menu(
                  controller: _menu,
                  entries: _entries,
                  child: const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _body(DocsLoad? load, Set<String> made, Doc? open) => switch (load) {
    null || DocsLoading() => const _Note('Loading docs...'),
    DocsFailed(:final message) => GestureDetector(
      onTap: () => docs.load(widget.repo),
      child: _Note("Couldn't load the docs: $message\nPress to try again."),
    ),
    DocsLoaded(:final tree)
        when tree.paths.isEmpty && tree.others.isEmpty && made.isEmpty =>
      const _Note('No Markdown files on this branch.'),
    DocsLoaded(:final tree) => SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _rows(_Folder.of(tree.paths, tree.others, made), 0, open),
      ),
    ),
  };

  List<Widget> _rows(_Folder folder, int depth, Doc? open) => [
    for (final path in folder.files)
      _Row(
        key: ValueKey(('file', path)),
        depth: depth,
        icon: Icons.document,
        label: path.split('/').last,
        selected: open?.path == path,
        link: () => _gitHubUrl(path),
        onPress: () => docs.open(Doc(repo: widget.repo, path: path)),
        onMenu: (press) => _openMenu(press, path),
      ),
    for (final sub in folder.folders) ...[
      _Row(
        key: ValueKey(('folder', sub.path)),
        depth: depth,
        icon: _isOpen(sub) ? Icons.folderOpen : Icons.folder,
        label: sub.name,
        muted: !sub.hasDocs,
        count: sub.hasDocs ? sub.docCount : null,
        onPress: () => _toggle(sub),
        onMenu: (press) => _openMenu(press, sub.path, true),
      ),
      if (_isOpen(sub)) ..._rows(sub, depth + 1, open),
    ],
    for (final path in folder.others)
      _Row(
        key: ValueKey(('file', path)),
        depth: depth,
        icon: Icons.document,
        label: path.split('/').last,
        muted: true,
        link: () => _gitHubUrl(path),
        onPress: () => _openOnGitHub(path),
        onMenu: (press) => _openMenu(press, path),
      ),
  ];

  /// The page of a file that isn't a doc.
  void _openOnGitHub(String path) {
    if (_gitHubUrl(path) case final url?) openUrl(url);
  }

  /// A file's page on GitHub.
  String? _gitHubUrl(String path) {
    final repository = repositories.find(widget.repo);
    final load = docs.trees.peek()[widget.repo];
    if (repository == null || load is! DocsLoaded) return null;
    final url = Uri(
      scheme: 'https',
      host: 'github.com',
      pathSegments: [
        ...repository.nameWithOwner.split('/'),
        'blob',
        ...load.tree.branch.split('/'),
        ...path.split('/'),
      ],
    );
    return '$url';
  }
}

/// A folder of the tree: its docs, then its folders, those with docs first,
/// then its other files, each by name.
class _Folder {
  _Folder(this.path);

  /// Built from the docs' `paths`, the other files' and the folders made
  /// with neither.
  factory _Folder.of(
    List<String> paths,
    List<String> others,
    Set<String> empty,
  ) {
    final root = _Folder('');
    _Folder at(Iterable<String> parts) {
      var folder = root;
      for (final part in parts) {
        folder = folder._folders.putIfAbsent(
          part,
          () => _Folder(folder.path.isEmpty ? part : '${folder.path}/$part'),
        );
      }
      return folder;
    }

    _Folder of(String file) {
      final parts = file.split('/');
      return at(parts.take(parts.length - 1));
    }

    for (final path in paths) {
      of(path).files.add(path);
    }
    for (final path in others) {
      of(path).others.add(path);
    }
    for (final path in empty) {
      at(path.split('/'));
    }
    return root;
  }

  final String path;
  final _folders = <String, _Folder>{};
  final files = <String>[];

  /// The files that aren't docs.
  final others = <String>[];

  String get name => path.split('/').last;

  /// The docs in it, and in the folders under it.
  int get docCount =>
      _folders.values.fold(files.length, (sum, f) => sum + f.docCount);

  bool get hasDocs => docCount > 0;

  List<_Folder> get folders => _folders.values.toList()
    ..sort((a, b) {
      if (a.hasDocs != b.hasDocs) return a.hasDocs ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
}

/// A row of the tree, indented by its depth; gray while its doc is open,
/// gray on hover. A muted one has its icon and label grayed out.
class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.depth,
    required this.icon,
    required this.label,
    required this.onPress,
    required this.onMenu,
    this.selected = false,
    this.muted = false,
    this.count,
    this.link,
  });

  final int depth;
  final Icons icon;
  final String label;
  final VoidCallback onPress;
  final GestureTapUpCallback onMenu;
  final bool selected;
  final bool muted;

  /// A number at the row's right.
  final int? count;

  /// A file's page on GitHub: its row drags into the terminal.
  final String? Function()? link;

  @override
  Widget build(BuildContext context) {
    if (link == null) return _row(context);
    return LayoutBuilder(
      builder: (context, constraints) => SlopDraggable<String>(
        data: label,
        dragAnchorStrategy: childDragAnchorStrategy,
        onDragStarted: () => linkDrag.start([?link!()]),
        onDragEnd: (_) => linkDrag.end(),
        feedback: SizedBox(width: constraints.maxWidth, child: _row(context)),
        child: _row(context),
      ),
    );
  }

  Widget _row(BuildContext context) => GestureDetector(
    onSecondaryTapUp: onMenu,
    child: PressableBox(
      mouseCursor: buttonCursor,
      onPress: onPress,
      style: BoxStyler()
          .height(32)
          .padding(.only(left: 10.0 + depth * 16, right: 10))
          .borderRadius(.all(TwRadius.md()))
          .color(selected ? GD.sidebarPrimary() : const Color(0x00000000))
          .onHovered(
            .color(selected ? GD.sidebarPrimaryHover() : GD.sidebarAccent()),
          ),
      child: Row(
        spacing: 8,
        children: [
          GitIcon(icon, size: 20, color: muted ? GD.mutedForeground : null),
          Expanded(
            child: Label(
              label,
              maxLines: 1,
              color: muted ? GD.mutedForeground : GD.foreground,
            ),
          ),
          if (count case final count?)
            Label('$count', size: TwText.sm, color: GD.mutedForeground),
        ],
      ),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Label(text, size: TwText.sm, color: GD.mutedForeground),
  );
}
