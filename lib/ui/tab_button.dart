/// Figma "TabButton": a sidebar row. Selected it is green (darker on
/// hover); hovered, gray with a "more" button. A repository's "more"
/// button (or a right click) opens its menu: favorite or unfavorite it,
/// open it on GitHub, remove it.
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
import 'icon.dart';
import 'menu.dart';

class TabButton extends SignalStatefulWidget {
  const TabButton(this.target, this.icon, {super.key});

  final Nav target;
  final Icons icon;

  @override
  State<TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<TabButton> {
  final _menu = MenuController();
  bool _hovered = false;
  bool _menuOpen = false;

  Nav get target => widget.target;

  void _openMenu() {
    if (target.repository != null) _menu.open();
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
          onSecondaryTapUp: (_) => _openMenu(),
          child: PressableBox(
            mouseCursor: buttonCursor,
            onPress: () => switch (target) {
              // Search opens the search modal; it is not a page.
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
                Expanded(child: Label(target.title, maxLines: 1)),
                if (target.repository != null)
                  Opacity(
                    opacity: _hovered || _menuOpen ? 1 : 0,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _openMenu,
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

  /// Figma "RepositoryMenu": favorite or unfavorite it, open it on GitHub,
  /// remove it. Other rows have none.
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
      MenuItem(
        'Open on GitHub',
        icon: Icons.book,
        onSelect: () => openUrl('https://github.com/${repo.nameWithOwner}'),
      ),
      const MenuSeparator(),
      MenuItem(
        'Remove repository',
        icon: Icons.delete,
        destructive: true,
        onSelect: () => repositories.remove(id),
      ),
    ];
  }
}
