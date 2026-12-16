/// Figma "RepositoryMenu" / "ProfileMenu": a small menu anchored under the
/// element that opened it, on Flutter's [RawMenuAnchor] styled with Mix. A
/// press beside it, Escape or choosing an item closes it.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';

import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'icon.dart';

/// One row of a [Menu].
sealed class MenuEntry {
  const MenuEntry();
}

/// A small gray heading ("Appearance").
class MenuTitle extends MenuEntry {
  const MenuTitle(this.label);

  final String label;
}

/// A line between groups.
class MenuSeparator extends MenuEntry {
  const MenuSeparator();
}

class MenuItem extends MenuEntry {
  const MenuItem(
    this.label, {
    required this.onSelect,
    this.icon,
    this.checked = false,
    this.destructive = false,
  });

  final String label;

  /// Null: the item is grayed out and can't be chosen.
  final VoidCallback? onSelect;
  final Icons? icon;

  /// Shows a check mark at its end.
  final bool checked;

  /// Red: it removes something.
  final bool destructive;
}

const _width = 224.0;

/// Whether the keyboard is in an open menu, which takes Escape itself.
bool menuHasFocus() =>
    FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<_Panel>() !=
    null;

/// The menu of `entries` (made as it opens). Opened with a `position` (a
/// press's global one), it opens there, kept inside the window. Else it is
/// under `child`, which anchors it: lined up with its left edge, or its right edge when `alignEnd` (a
/// button at a row's right end, so the menu doesn't run past it).
class Menu extends StatelessWidget {
  const Menu({
    super.key,
    required this.controller,
    required this.entries,
    required this.child,
    this.alignEnd = false,
    this.onOpenChanged,
  });

  final MenuController controller;
  final List<MenuEntry> Function() entries;
  final Widget child;
  final bool alignEnd;

  /// Told when the menu opens (true) and closes (false).
  final ValueChanged<bool>? onOpenChanged;

  @override
  Widget build(BuildContext context) => RawMenuAnchor(
    controller: controller,
    consumeOutsideTaps: true,
    onOpen: () => onOpenChanged?.call(true),
    onClose: () => onOpenChanged?.call(false),
    overlayBuilder: (context, info) {
      final anchor = info.anchorRect;
      final panel = TapRegion(
        groupId: info.tapRegionGroupId,
        // RawMenuAnchor's own outside tap closes only submenus: a press
        // beside the menu (its anchor is in its group) closes it here.
        onTapOutside: (_) => controller.close(),
        child: _Panel(controller: controller, entries: entries()),
      );
      // The app's one overlay fills the window, so the press's global
      // position is the overlay's too.
      if (info.position case final press?) {
        return Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _AtPress(press),
            child: panel,
          ),
        );
      }
      return Positioned(
        top: anchor.bottom + 4,
        left: alignEnd ? null : anchor.left,
        right: alignEnd ? info.overlaySize.width - anchor.right : null,
        child: panel,
      );
    },
    child: child,
  );
}

/// Puts the menu's top left corner at the press, or its right or bottom
/// edge there where it wouldn't fit.
class _AtPress extends SingleChildLayoutDelegate {
  const _AtPress(this.press);

  final Offset press;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    double place(double at, double length, double room) =>
        at + length <= room ? at : (at - length).clamp(0, room);
    return Offset(
      place(press.dx, childSize.width, size.width),
      place(press.dy, childSize.height, size.height),
    );
  }

  @override
  bool shouldRelayout(_AtPress old) => old.press != press;
}

class _Panel extends StatefulWidget {
  const _Panel({required this.controller, required this.entries});

  final MenuController controller;
  final List<MenuEntry> entries;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  // A click in another app or window doesn't reach Flutter's tap regions:
  // the menu closes when GitDash's window stops being the active one, as
  // native menus do.
  late final AppLifecycleListener _lifecycle;

  MenuController get controller => widget.controller;
  List<MenuEntry> get entries => widget.entries;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onInactive: controller.close);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): controller.close,
    },
    child: Focus(
      autofocus: true,
      child: ColumnBox(
        style: FlexBoxStyler()
            .width(_width)
            .padding(.all(TwSpacing.s1()))
            .borderRadius(.all(TwRadius.lg()))
            .border(.all(.color(GD.border())))
            .color(GD.popover())
            .decoration(shadowLg)
            .crossAxisAlignment(.stretch)
            .mainAxisSize(.min),
        children: [for (final entry in entries) _row(entry)],
      ),
    ),
  );

  Widget _row(MenuEntry entry) => switch (entry) {
    MenuTitle(:final label) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
      child: Label(
        label,
        size: TwText.xs,
        weight: semibold,
        color: GD.mutedForeground,
      ),
    ),
    MenuSeparator() => RemixDivider(
      style: RemixDividerStyle()
          .thickness(1)
          .margin(.vertical(4))
          .color(GD.secondaryHover()),
    ),
    MenuItem() => _item(entry),
  };

  Widget _item(MenuItem item) {
    final tint = item.destructive ? GD.destructive : GD.mutedForeground;
    final onSelect = item.onSelect;
    final row = PressableBox(
      enabled: onSelect != null,
      mouseCursor: onSelect == null ? SystemMouseCursors.basic : buttonCursor,
      onPress: () {
        controller.close();
        onSelect?.call();
      },
      style: BoxStyler()
          .height(32)
          .padding(.horizontal(8))
          .borderRadius(.all(TwRadius.md()))
          .onHovered(.color(GD.secondary()))
          .onFocused(.color(GD.secondary())),
      child: Row(
        spacing: 8,
        children: [
          // Larger than Figma's 16: these icons, drawn on a 24px grid,
          // fill less of their box than Figma's do.
          if (item.icon case final icon?)
            GitIcon(icon, size: 20, color: tint)
          else
            const SizedBox(width: 20),
          Expanded(
            child: Label(
              item.label,
              size: TwText.sm,
              weight: medium,
              maxLines: 1,
              color: item.destructive ? GD.destructive : GD.foreground,
            ),
          ),
          if (item.checked)
            const GitIcon(Icons.checkmark, size: 16, color: GD.success),
        ],
      ),
    );
    return onSelect == null ? Opacity(opacity: 0.5, child: row) : row;
  }
}
