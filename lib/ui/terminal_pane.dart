/// The terminal pane, under a project's page between the sidebars: a strip of
/// that project's tabs and the selected tab's shell. Tasks and docs dragged onto it paste their
/// GitHub links at the prompt ([linkDrag]).
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';
import 'package:xterm/xterm.dart';

import '../state/terminal.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'confirm_modal.dart';
import 'drag.dart';
import 'icon.dart';

/// The keys that pick a tab with Command, the first tab's first.
final _digits = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
];

/// Command-T opens a tab, Command-W closes it and Command-1 to 9 go to the
/// tab at that place, while the terminal has the focus. Shift-Return starts a
/// new line without running what is typed. Control-` (the interface's) is
/// kept from the shell.
KeyEventResult _onKey(TerminalTab tab, KeyEvent event) {
  final keyboard = HardwareKeyboard.instance;
  final key = event.logicalKey;
  final returns =
      key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter;
  if (returns &&
      keyboard.isShiftPressed &&
      !keyboard.isMetaPressed &&
      !keyboard.isControlPressed &&
      !keyboard.isAltPressed) {
    // A terminal has no Shift-Return of its own: this is Option-Return, which
    // zsh and programs like Claude Code take for a new line.
    if (event is! KeyUpEvent) tab.terminal.textInput('\x1b\r');
    return KeyEventResult.handled;
  }
  final toggles =
      key == LogicalKeyboardKey.backquote && keyboard.isControlPressed;
  final command =
      keyboard.isMetaPressed &&
      !keyboard.isControlPressed &&
      !keyboard.isAltPressed &&
      !keyboard.isShiftPressed;
  final adds = command && key == LogicalKeyboardKey.keyT;
  final closes = command && key == LogicalKeyboardKey.keyW;
  final at = command ? _digits.indexOf(key) : -1;
  if (!toggles && !adds && !closes && at < 0) return KeyEventResult.ignored;
  if (event is KeyDownEvent) {
    if (adds) terminals.add();
    if (closes) _close(tab);
    final tabs = terminals.tabs.peek();
    if (at >= 0 && at < tabs.length) terminals.select(tabs[at]);
  }
  return KeyEventResult.handled;
}

/// Closes `tab`, asking first if a program is running in it.
Future<void> _close(TerminalTab tab) async {
  final program = await tab.running();
  if (program == null) return terminals.close(tab);
  // Else the keys meant for the prompt go on to the shell.
  tab.focus.unfocus();
  confirm(
    title: 'Close this terminal?',
    message: '$program is still running in it. Closing the tab ends it.',
    action: 'Close',
    onConfirm: () => terminals.close(tab),
    onCancel: tab.focus.requestFocus,
  );
}

class TerminalPane extends StatelessWidget {
  const TerminalPane({super.key});

  /// A press outside the pane lets go of the keyboard focus, so the root
  /// panes take their keys again (Command-1 to 9 pick a project there).
  @override
  Widget build(BuildContext context) => TapRegion(
    onTapOutside: (_) => terminals.selected.peek()?.focus.unfocus(),
    child: _pane(),
  );

  Widget _pane() => DragTarget<Object>(
    onWillAcceptWithDetails: (_) => linkDrag.urls != null,
    onAcceptWithDetails: (_) =>
        terminals.selected.peek()?.pasteLinks(linkDrag.urls ?? const []),
    builder: (context, over, _) => KeyedSubtree(
      key: linkDrag.target,
      child: Box(
        style: BoxStyler()
            .color(GD.terminal())
            .border(
              .all(
                .color(over.isNotEmpty ? GD.ring() : const Color(0x00000000)),
              ),
            ),
        child: SignalBuilder(
          builder: (context) {
            final tab = terminals.selected.value;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Tabs(),
                Expanded(
                  child: tab == null
                      ? Center(
                          child: Label(
                            terminals.error.value ?? 'No terminal open.',
                            color: GD.mutedForeground,
                          ),
                        )
                      : TerminalView(
                          tab.terminal,
                          key: ObjectKey(tab),
                          controller: tab.controller,
                          focusNode: tab.focus,
                          theme: _theme(context),
                          textStyle: const TerminalStyle(
                            fontSize: 13,
                            fontFamily: fontMono,
                          ),
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                          onKeyEvent: (_, event) => _onKey(tab, event),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _Tabs extends SignalWidget {
  const _Tabs();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: Row(
      spacing: 4,
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 4,
              children: [
                for (final (i, tab) in terminals.tabs.value.indexed)
                  _Tab(
                    tab,
                    key: ObjectKey(tab),
                    shortcut: i < 9 ? i + 1 : null,
                  ),
                IconButton(Icons.add, size: 20, onPress: terminals.add),
              ],
            ),
          ),
        ),
        IconButton(Icons.dismiss, size: 20, onPress: terminals.hide),
      ],
    ),
  );
}

class _Tab extends SignalWidget {
  const _Tab(this.tab, {super.key, this.shortcut});

  final TerminalTab tab;

  /// The digit that picks it with Command; it shows at the tab's end while
  /// Command is held.
  final int? shortcut;

  @override
  Widget build(BuildContext context) {
    final selected = terminals.selected.value == tab;
    return PressableBox(
      mouseCursor: buttonCursor,
      onPress: () => terminals.select(tab),
      style: BoxStyler()
          .height(28)
          .padding(.only(left: 10, right: 6))
          .borderRadius(.all(TwRadius.md()))
          .color(selected ? GD.sidebarPrimary() : const Color(0x00000000))
          .onHovered(
            .color(selected ? GD.sidebarPrimaryHover() : GD.sidebarAccent()),
          ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Label(tab.title.value, maxLines: 1),
          ),
          if (shortcut case final number? when commandHeld.value)
            ShortcutHint('$number')
          else
            IconButton(
              Icons.dismiss,
              size: 16,
              padding: 1,
              onPress: () => _close(tab),
            ),
        ],
      ),
    );
  }
}

/// The app's colors, with GitHub's terminal palette for the sixteen ANSI ones.
TerminalTheme _theme(BuildContext context) {
  final dark = GD.background.resolve(context).computeLuminance() < 0.5;
  final c = [
    for (final value
        in dark
            ? const [
                0xFF484F58, 0xFFFF7B72, 0xFF3FB950, 0xFFD29922, //
                0xFF58A6FF, 0xFFBC8CFF, 0xFF39C5CF, 0xFFB1BAC4,
                0xFF6E7681, 0xFFFFA198, 0xFF56D364, 0xFFE3B341,
                0xFF79C0FF, 0xFFD2A8FF, 0xFF56D4DD, 0xFFF0F6FC,
              ]
            : const [
                0xFF24292F, 0xFFCF222E, 0xFF116329, 0xFF4D2D00, //
                0xFF0969DA, 0xFF8250DF, 0xFF1B7C83, 0xFF6E7781,
                0xFF57606A, 0xFFA40E26, 0xFF1A7F37, 0xFF633C01,
                0xFF218BFF, 0xFFA475F9, 0xFF3192AA, 0xFF8C959F,
              ])
      Color(value),
  ];
  return TerminalTheme(
    cursor: GD.caret.resolve(context),
    selection: GD.selection.resolve(context),
    foreground: GD.foreground.resolve(context),
    background: GD.terminal.resolve(context),
    black: c[0],
    red: c[1],
    green: c[2],
    yellow: c[3],
    blue: c[4],
    magenta: c[5],
    cyan: c[6],
    white: c[7],
    brightBlack: c[8],
    brightRed: c[9],
    brightGreen: c[10],
    brightYellow: c[11],
    brightBlue: c[12],
    brightMagenta: c[13],
    brightCyan: c[14],
    brightWhite: c[15],
    searchHitBackground: GD.warning.resolve(context),
    searchHitBackgroundCurrent: GD.success.resolve(context),
    searchHitForeground: const Color(0xFF000000),
  );
}
