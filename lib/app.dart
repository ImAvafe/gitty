/// GitDash's root: the theme for the appearance, then the sign-in screen
/// until someone is signed in, then the interface.
library;

import 'dart:developer' as developer;

import 'package:flutter/material.dart' show DefaultMaterialLocalizations;
import 'package:flutter/widgets.dart';
import 'package:signals/signals_flutter.dart';

import 'state/navigation.dart';
import 'state/preferences.dart';
import 'state/repositories.dart';
import 'state/user.dart';
import 'theme/gitdash_theme.dart';
import 'ui/interface.dart';
import 'ui/sign_in.dart';

/// Shows the saved appearance, signs in with the saved token, and fetches
/// the boards whenever someone signs in.
void connectGitHub() {
  preferences.apply();
  userState.restore();
  effect(() {
    final signIn = userState.signIn.value;
    untracked(() {
      switch (signIn) {
        case SignedIn():
          repositories.refresh();
        case Failed(:final message):
          developer.log('GitHub sign-in: $message', name: 'gitdash');
        default:
      }
    });
  });
  // Opening a board fetches it anew.
  effect(() {
    final nav = navigation.selected.value;
    untracked(() {
      if (userState.signIn.peek() is SignedIn) repositories.refreshShown(nav);
    });
  });
}

class GitDashApp extends StatefulWidget {
  const GitDashApp({super.key});

  @override
  State<GitDashApp> createState() => _GitDashAppState();
}

class _GitDashAppState extends State<GitDashApp> {
  /// The one screen, in an overlay of its own: the app needs no routes, but
  /// drags and menus float in an [Overlay].
  late final _screen = OverlayEntry(
    builder: (context) => SignalBuilder(
      builder: (context) => userState.signIn.value is SignedIn
          ? const Interface()
          : const SignInScreen(),
    ),
  );

  @override
  void dispose() {
    _screen
      ..remove()
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'GitDash',
    color: const Color(0xFF16A34A),
    debugShowCheckedModeBanner: false,
    // Selectable text hands Escape up as a DismissIntent; with nothing over
    // it to close (no modal), it does nothing rather than throw.
    actions: {
      ...WidgetsApp.defaultActions,
      DismissIntent: DoNothingAction(consumesKey: false),
    },
    localizationsDelegates: const [
      DefaultMaterialLocalizations.delegate,
      DefaultWidgetsLocalizations.delegate,
    ],
    builder: (context, _) => SignalBuilder(
      builder: (context) => gitdashScope(
        brightness: preferences.brightness(
          MediaQuery.platformBrightnessOf(context),
        ),
        child: Builder(
          builder: (context) => DefaultTextStyle(
            style: TextStyle(
              fontFamily: fontSans,
              fontSize: 14,
              color: GD.foreground.resolve(context),
            ),
            // Lists stop at their ends, without macOS's rubber band.
            child: ScrollConfiguration(
              behavior: const _NoBounce(),
              child: Overlay(initialEntries: [_screen]),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Flutter's scrolling, but clamped at the ends on macOS too, where it
/// bounces by default.
class _NoBounce extends ScrollBehavior {
  const _NoBounce();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();
}
