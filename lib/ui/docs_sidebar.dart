/// The docs sidebar, at the window's right on a repository's page: the
/// Markdown files on its default branch, in their folders (folders without
/// any left out). Pressing a folder opens or closes it; pressing a file
/// opens it in place of the board.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../state/docs.dart';
import '../state/repositories.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'icon.dart';

/// The docs sidebar's width.
const docsSidebarWidth = 256.0;

class DocsSidebar extends StatefulWidget {
  const DocsSidebar(this.repo, {super.key});

  final RepoId repo;

  @override
  State<DocsSidebar> createState() => _DocsSidebarState();
}

class _DocsSidebarState extends State<DocsSidebar> {
  /// The folders open, by path.
  final _expanded = <String>{};

  @override
  void initState() {
    super.initState();
    // Not while building: loading sets signals.
    Future.microtask(() => docs.load(widget.repo));
  }

  void _toggle(String folder) => setState(() {
    if (!_expanded.remove(folder)) _expanded.add(folder);
  });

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
                  child: SignalBuilder(
                    builder: (context) =>
                        _body(docs.trees.value[widget.repo], docs.shown()?.doc),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _body(DocsLoad? load, Doc? open) => switch (load) {
    null || DocsLoading() => const _Note('Loading docs...'),
    DocsFailed(:final message) => GestureDetector(
      onTap: () => docs.load(widget.repo, force: true),
      child: _Note("Couldn't load the docs: $message\nPress to try again."),
    ),
    DocsLoaded(:final tree) when tree.paths.isEmpty => const _Note(
      'No Markdown files on this branch.',
    ),
    DocsLoaded(:final tree) => SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _rows(_Folder.of(tree.paths), 0, open),
      ),
    ),
  };

  List<Widget> _rows(_Folder folder, int depth, Doc? open) => [
    for (final sub in folder.folders) ...[
      _Row(
        key: ValueKey(('folder', sub.path)),
        depth: depth,
        icon: _expanded.contains(sub.path) ? Icons.folderOpen : Icons.folder,
        label: sub.name,
        onPress: () => _toggle(sub.path),
      ),
      if (_expanded.contains(sub.path)) ..._rows(sub, depth + 1, open),
    ],
    for (final path in folder.files)
      _Row(
        key: ValueKey(('file', path)),
        depth: depth,
        icon: Icons.document,
        label: path.split('/').last,
        selected: open?.path == path,
        onPress: () => docs.open(Doc(repo: widget.repo, path: path)),
      ),
  ];
}

/// A folder of the tree: its folders, then its files, each by name.
class _Folder {
  _Folder(this.path);

  /// Built from the files' `paths`.
  factory _Folder.of(List<String> paths) {
    final root = _Folder('');
    for (final path in paths) {
      final parts = path.split('/');
      var folder = root;
      for (final part in parts.take(parts.length - 1)) {
        folder = folder._folders.putIfAbsent(
          part,
          () => _Folder(folder.path.isEmpty ? part : '${folder.path}/$part'),
        );
      }
      folder.files.add(path);
    }
    return root;
  }

  final String path;
  final _folders = <String, _Folder>{};
  final files = <String>[];

  String get name => path.split('/').last;

  List<_Folder> get folders =>
      _folders.values.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// A row of the tree, indented by its depth; green while its doc is open,
/// gray on hover.
class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.depth,
    required this.icon,
    required this.label,
    required this.onPress,
    this.selected = false,
  });

  final int depth;
  final Icons icon;
  final String label;
  final VoidCallback onPress;
  final bool selected;

  @override
  Widget build(BuildContext context) => PressableBox(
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
        GitIcon(icon, size: 20),
        Expanded(child: Label(label, maxLines: 1)),
      ],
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
