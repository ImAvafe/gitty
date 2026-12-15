# GitDash

Your GitHub Projects as boards, on macOS. Each repository you add gets a
GitHub Project ("{name} - GitDash") whose Status columns GitDash shows as a
board you can drag cards across. GitDash talks to GitHub directly; your token
stays in your Keychain.

Built with Flutter, [Mix](https://pub.dev/packages/mix) and
[Remix](https://pub.dev/packages/remix) for the interface,
[Signals](https://pub.dev/packages/signals) for state, and
[window_manager](https://pub.dev/packages/window_manager) for the frameless
window. The design lives in Figma.

## Run

```bash
flutter run -d macos
```

## Layout

- `lib/github/`: GitHub's GraphQL API, device-flow sign-in, and the native
  bridge (Keychain, links, appearance) in `macos/Runner/MainFlutterWindow.swift`.
- `lib/state/`: the app's state as signals (sign-in, repositories, issues,
  the issue view, search, navigation, preferences), saved to
  `~/Library/Containers/io.github.imavafe.gitdash/…/gitdash.json`.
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

Builds `GitDash Dev.dmg` at the project root: a launcher app that opens
Terminal and runs `flutter run -d macos` in this checkout (hot reload and logs
in that window). The checkout's path is built in, so run it again if the
repository moves. The first launch asks to let it control Terminal.
