# GitDash

Your GitHub Projects as boards, on macOS. Each repository you add gets a GitHub Project, titled with its name, whose Status columns GitDash shows as a board you can drag cards across. GitDash talks to GitHub directly; your token stays in your Keychain. Each project has a terminal (Control-`) under its board, whose tabs, their folders and old output come back the next time (they are kept unencrypted on your Mac); drag a task or doc into it to paste its GitHub link. So that its shell can reach your files, the app runs without the macOS App Sandbox.

Built with Flutter, [Mix](https://pub.dev/packages/mix) and [Remix](https://pub.dev/packages/remix) for the interface, [Signals](https://pub.dev/packages/signals) for state, and [window_manager](https://pub.dev/packages/window_manager) for the frameless window, and [xterm](https://pub.dev/packages/xterm) with [flutter_pty](https://pub.dev/packages/flutter_pty) for the terminal. The design lives in Figma.

## Run

```bash
flutter run -d macos
```

## Layout

- `lib/github/`: GitHub's GraphQL API, device-flow sign-in, and the native bridge (Keychain, links, appearance) in `macos/Runner/MainFlutterWindow.swift`.
- `lib/state/`: the app's state as signals (sign-in, repositories, issues, the issue view, search, navigation, preferences). GitHub is the source of truth: a board is a Project whose short description is `GitDash board for owner/name`, its name is the Project's title, and removing it closes the Project. Only what GitHub can't hold (the sidebar's order, favorites and the appearance) is saved, to `~/Library/Application Support/io.github.imavafe.GitDash/gitdash.json`.
- `lib/theme/`: Tailwind tokens and GitDash's colors, as a `MixScope`.
- `lib/ui/`: the interface, one file per Figma component.

## Tools

```bash
SCREENSHOTS=1 flutter test test/tool/screenshots_test.dart
```

Renders 1920×1080 screenshots with sample data into `build/screenshots/`.

```bash
tool/build_dev_dmg.sh
```

Builds `GitDash Dev.dmg` at the project root: a launcher app that runs `flutter run -d macos` in this checkout in the background, with no Terminal window. Flutter's output goes to `~/Library/Logs/GitDash Dev.log`. The checkout's path and your shell's `PATH` are built in, so run it again if either changes.
