/// The menu bar icon: GitDash keeps running there when its window is
/// closed. Its menu opens the window, opens search, or quits.
library;

import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'ui/interface.dart';

/// Held for as long as the app runs: a collected icon leaves the menu bar.
// ignore: unused_element
TrayIcon? _icon;

Future<void> showWindow() async {
  await windowManager.show();
  await windowManager.focus();
}

void setUpTray() {
  final icon = TrayIcon.create();
  if (icon == null) return;
  icon.icon = ImageAsset.fromAsset('assets/tray_icon.png');
  // Drawn in the menu bar's own color, light or dark.
  icon.isIconTemplate = true;
  icon.setTooltip('GitDash');

  final menu = Menu.create()!;
  void item(String label, void Function() onClick) {
    final item = MenuItem.createWithLabelAndType(label, MenuItemType.normal)!;
    item.addListener((event) {
      if (event is MenuItemClickedEvent) onClick();
    });
    menu.addItem(item);
  }

  item('Open GitDash', showWindow);
  item('Search…', () async {
    await showWindow();
    toggleSearch();
  });
  menu.addSeparator();
  item('Quit GitDash', () async {
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  });

  icon.setContextMenu(menu);
  icon.setContextMenuTrigger(ContextMenuTrigger.clicked);
  icon.setVisible(true);
  _icon = icon;
}

/// Closing the window hides it; the menu bar icon brings it back.
class HideOnClose with WindowListener {
  @override
  void onWindowClose() => windowManager.hide();
}
