# Third-party code

Packages kept here instead of coming from pub.dev, so that they change only
when we change them.

## xterm2

The terminal pane's emulator: [xterm2](https://pub.dev/packages/xterm2) 5.6.0,
with `xterm2_core` 1.1.0 in `core/`. MIT, see `xterm2/LICENSE`. It is a young
fork of `xterm`, whose last release misplaces what Claude Code draws.

Changes from the published package (list any new ones here):

- `pubspec.yaml`: `xterm2_core` is the copy in `core/`.
- Left out: `bin`, `example`, `media`, `script` and `core/benchmark`.

To update, replace the files with a newer release's and make these changes
again. Its own tests: `flutter test` in `xterm2`, and in `xterm2/core`.
