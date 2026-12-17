/// Figma "TabButton": a sidebar row. Selected it is gray (darker on
/// hover); hovered, gray with a "more" button. A repository's "more"
/// button (or a right click) opens its menu: favorite or unfavorite it,
/// rename it (in GitDash: its row turns into a field, Return saves and
/// Escape cancels), open it on GitHub, copy its link, remove it.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../github/native.dart';
import '../state/navigation.dart';
import '../state/repositories.dart';
import '../state/search.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'confirm_modal.dart';
import 'icon.dart';
import 'menu.dart';
import 'task_modal.dart';
import 'task.dart' show copyLinks;

class TabButton extends SignalStatefulWidget {
  const TabButton(this.target, this.icon, {super.key, this.shortcut});

  final Nav target;
  final Icons icon;

  /// The key (a digit or a letter) that goes here with Command; it shows
  /// at the row's end while Command is held.
  final String? shortcut;

  @override
  State<TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<TabButton> {
  final _menu = MenuController();
  final _draft = TextEditingController();
  final _focus = FocusNode();
  bool _hovered = false;
  bool _menuOpen = false;
  bool _renaming = false;

  @override
  void initState() {
    super.initState();
    // Pressing elsewhere saves the name, as Return does.
    _focus.addListener(() {
      if (!_focus.hasFocus) _saveName();
    });
  }

  @override
  void dispose() {
    _draft.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _rename() {
    final id = target.repository;
    final repo = id == null ? null : repositories.find(id);
    if (repo == null) return;
    _draft.text = repo.title;
    _draft.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _draft.text.length,
    );
    setState(() => _renaming = true);
  }

  void _saveName() {
    if (!_renaming) return;
    setState(() => _renaming = false);
    if (target.repository case final id?) repositories.rename(id, _draft.text);
  }

  Nav get target => widget.target;

  void _openMenu(TapUpDetails press) {
    if (target.repository != null) {
      _menu.open(position: press.globalPosition);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = navigation.selected.value == target;
    return Menu(
      controller: _menu,
      entries: _repositoryMenu,
      onOpenChanged: (open) => setState(() => _menuOpen = open),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onSecondaryTapUp: _openMenu,
          child: PressableBox(
            mouseCursor: buttonCursor,
            onPress: () => switch (target) {
              // New and Search open modals; they are not pages.
              NewTaskNav() => newTask(),
              SearchNav() => search.show(),
              _ => navigation.selected.value = target,
            },
            style: BoxStyler()
                .height(32)
                .padding(.horizontal(TwSpacing.s2_5()))
                .borderRadius(.all(TwRadius.md()))
                .color(selected ? GD.sidebarPrimary() : const Color(0x00000000))
                .onHovered(
                  .color(
                    selected ? GD.sidebarPrimaryHover() : GD.sidebarAccent(),
                  ),
                ),
            child: Row(
              spacing: 8,
              children: [
                GitIcon(widget.icon),
                Expanded(
                  child: _renaming
                      ? GitTextField(
                          controller: _draft,
                          focusNode: _focus,
                          autofocus: true,
                          onSubmitted: (_) => _saveName(),
                          onEscape: () => setState(() => _renaming = false),
                        )
                      : Label(target.title, maxLines: 1),
                ),
                if (widget.shortcut case final key?
                    when commandHeld.value && !_renaming)
                  ShortcutHint(key)
                else if (target.repository != null && !_renaming)
                  Opacity(
                    opacity: _hovered || _menuOpen ? 1 : 0,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: _openMenu,
                      child: const GitIcon(Icons.more, size: 16),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Figma "RepositoryMenu": favorite or unfavorite it, rename it, open it
  /// on GitHub, copy its link, remove it. Other rows have none.
  List<MenuEntry> _repositoryMenu() {
    final id = target.repository;
    final repo = id == null ? null : repositories.find(id);
    if (id == null || repo == null) return const [];
    return [
      if (repo.favorite)
        MenuItem(
          'Remove from favorites',
          icon: Icons.starOff,
          onSelect: () => repositories.toggleFavorite(id),
        )
      else
        MenuItem(
          'Add to favorites',
          icon: Icons.star,
          onSelect: () => repositories.toggleFavorite(id),
        ),
      MenuItem('Rename', icon: Icons.edit, onSelect: _rename),
      MenuItem(
        'Open on GitHub',
        icon: Icons.book,
        onSelect: () => openUrl('https://github.com/${repo.nameWithOwner}'),
      ),
      MenuItem(
        'Copy link',
        icon: Icons.link,
        onSelect: () => copyLinks(['https://github.com/${repo.nameWithOwner}']),
      ),
      const MenuSeparator(),
      MenuItem(
        'Remove project',
        icon: Icons.delete,
        destructive: true,
        onSelect: () => confirm(
          title: 'Remove ${repo.title}?',
          message:
              'Its GitHub Project is closed, with its issues kept. Adding it '
              'again reopens it.',
          action: 'Remove',
          onConfirm: () => repositories.remove(id),
        ),
      ),
    ];
  }
}
