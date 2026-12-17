/// Figma "Sidebar": the profile and buttons on top, then the views, the
/// favorite repositories and all repositories, as tab buttons. Repository
/// rows drag up or down to reorder ([SidebarDrag]); Favorites follow the
/// Repositories order.
library;

import 'dart:developer' as developer;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../state/navigation.dart';
import '../state/repositories.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'drag.dart';
import 'icon.dart';
import 'profile.dart';
import 'tab_button.dart';

class Sidebar extends StatelessWidget {
  const Sidebar({super.key});

  @override
  Widget build(BuildContext context) => Box(
    style: BoxStyler().color(GD.sidebar()),
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitleStrip(),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                _Topbar(),
                Expanded(child: _Menus()),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Figma "Topbar": the profile and trend, notifications and the toggle.
class _Topbar extends StatelessWidget {
  const _Topbar();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 36,
    child: Row(
      children: [
        // Figma "TrendIndicator": how the user's activity is trending.
        // Figma has `up`, `mid` and `down`; only `up`'s icon is exported.
        const Expanded(
          child: Row(
            spacing: 4,
            children: [
              Flexible(child: Profile()),
              GitIcon(Icons.trendSparkle),
            ],
          ),
        ),
        IconButton(
          Icons.bell,
          onPress: () => developer.log('notifications', name: 'gitdash'),
        ),
        const SizedBox(width: 8),
        IconButton(
          Icons.sidebar,
          onPress: () => navigation.sidebarOpen.value = false,
        ),
      ],
    ),
  );
}

/// Figma "Menus".
class _Menus extends SignalWidget {
  const _Menus();

  @override
  Widget build(BuildContext context) {
    final all = repositories.list.value;
    final favorites = all.where((r) => r.favorite).toList();
    // Command-1 to 9: favorites first, then the other projects.
    final others = all.where((r) => !r.favorite).toList();
    String? shortcut(int i) => i < 9 ? '${i + 1}' : null;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TabButton(NewTaskNav(), Icons.add, shortcut: 'N'),
              TabButton(SearchNav(), Icons.search, shortcut: 'K'),
              TabButton(InboxNav(), Icons.inbox, shortcut: 'I'),
              TabButton(AssignedNav(), Icons.person, shortcut: 'A'),
            ],
          ),
          // Hidden until a repository is starred.
          if (favorites.isNotEmpty)
            _Section(
              title: 'Favorites',
              children: [
                for (final (i, repo) in favorites.indexed)
                  _Sortable(
                    key: ValueKey(('favorite', repo.id)),
                    section: Section.favorites,
                    id: repo.id,
                    first: favorites.first.id,
                    child: TabButton(
                      FavoriteNav(repo.id),
                      Icons.bookStar,
                      shortcut: shortcut(i),
                    ),
                  ),
              ],
            ),
          _Section(
            title: 'Projects',
            button: IconButton(
              Icons.add,
              size: 16,
              padding: 4,
              color: GD.mutedForeground,
              onPress: repositories.showPicker,
            ),
            children: [
              for (final repo in all)
                _Sortable(
                  key: ValueKey(('repository', repo.id)),
                  section: Section.repositories,
                  id: repo.id,
                  first: all.first.id,
                  child: TabButton(
                    RepositoryNav(repo.id),
                    Icons.book,
                    shortcut: repo.favorite
                        ? null
                        : shortcut(favorites.length + others.indexOf(repo)),
                  ),
                ),
            ],
          ),
          if (all.isEmpty)
            GestureDetector(
              onTap: repositories.showPicker,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Label(
                  'Add a project to see its board.',
                  size: TwText.sm,
                  color: GD.mutedForeground,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Figma "Section": a title (and an optional button at its end) over tab
/// buttons.
class _Section extends StatelessWidget {
  const _Section({required this.title, this.button, required this.children});

  final String title;
  final Widget? button;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 4,
    children: [
      SizedBox(
        height: 24,
        child: Padding(
          padding: const EdgeInsets.only(left: 12, right: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Label(title, weight: medium),
              ?button,
            ],
          ),
        ),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ],
  );
}

/// A repository row that drags up or down its section; a line in the
/// ring's color shows where it would land.
class _Sortable extends StatelessWidget {
  const _Sortable({
    super.key,
    required this.section,
    required this.id,
    required this.first,
    required this.child,
  });

  final Section section;
  final RepoId id;

  /// The section's first row: a drop at the top shows its line over it.
  final RepoId first;
  final Widget child;

  @override
  Widget build(BuildContext context) => DragRegistration(
    register: (owner, key) => sidebarDrag.register(owner, section, id, key),
    unregister: sidebarDrag.unregister,
    child: LayoutBuilder(
      builder: (context, constraints) => Draggable<RepoId>(
        data: id,
        axis: Axis.vertical,
        dragAnchorStrategy: childDragAnchorStrategy,
        onDragStarted: () => sidebarDrag.start(section, id),
        onDragUpdate: (details) {
          _pointer = details.globalPosition;
          sidebarDrag.update(_pointer);
        },
        onDragEnd: (_) => sidebarDrag.end(_pointer),
        feedback: Opacity(
          opacity: 0.8,
          child: SizedBox(width: constraints.maxWidth, child: child),
        ),
        childWhenDragging: Opacity(opacity: 0, child: child),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            child,
            // An Inbox draft dragged over it: a drop moves it here.
            Positioned.fill(
              child: IgnorePointer(
                child: SignalBuilder(
                  builder: (context) => inboxDrag.target.value == (section, id)
                      ? Box(
                          style: BoxStyler()
                              .borderRadius(.all(TwRadius.lg()))
                              .border(.all(.color(GD.ring())))
                              .color(GD.dropTarget()),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: -1,
              bottom: -1,
              child: IgnorePointer(
                child: SignalBuilder(
                  builder: (context) {
                    final slot = sidebarDrag.slot.value;
                    if (slot == null || slot.$1 != section) {
                      return const SizedBox.shrink();
                    }
                    final top = slot.$2 == null && first == id;
                    if (slot.$2 != id && !top) return const SizedBox.shrink();
                    return Align(
                      alignment: top
                          ? Alignment.topCenter
                          : Alignment.bottomCenter,
                      child: Box(
                        style: BoxStyler()
                            .height(2)
                            .borderRadius(.all(TwRadius.full()))
                            .color(GD.ring()),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Offset _pointer = Offset.zero;
