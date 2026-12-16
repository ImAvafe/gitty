import 'dart:ui' show AppExitResponse;

import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'state/terminal.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  // No system title bar: the sidebar and the page reach the window's top
  // edge, each with a strip of its own for the traffic lights and for
  // dragging the window.
  const options = WindowOptions(
    title: 'GitDash',
    size: Size(1280, 800),
    minimumSize: Size(800, 500),
    titleBarStyle: TitleBarStyle.hidden,
  );
  windowManager.waitUntilReadyToShow(options, () async {
    // Opens maximized: filling the screen beside the menu bar and the Dock.
    await windowManager.maximize();
    await windowManager.show();
    await windowManager.focus();
  });
  // Quitting saves the terminals' tabs first.
  AppLifecycleListener(
    onExitRequested: () async {
      await terminals.save();
      return AppExitResponse.exit;
    },
  );
  connectGitHub();
  runApp(const GitDashApp());
}
