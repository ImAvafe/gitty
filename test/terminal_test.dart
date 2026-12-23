// The terminal pane with a fake shell: showing it, its tabs, dragging links
// into it, and keeping what a sandboxed or older GitDash saved.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show FocusManager;
import 'package:flutter_test/flutter_test.dart';
import 'package:gitty/app.dart';
import 'package:gitty/github/api.dart';
import 'package:gitty/state/issues.dart';
import 'package:gitty/state/navigation.dart';
import 'package:gitty/state/repositories.dart';
import 'package:gitty/state/store.dart' as store;
import 'package:gitty/state/terminal.dart';
import 'package:gitty/state/user.dart';
import 'package:gitty/ui/confirm_modal.dart';
import 'package:gitty/ui/terminal_pane.dart';
import 'package:xterm2/xterm.dart' show CellAttr, TerminalView;

class _FakeShell implements Shell {
  _FakeShell(this.directory, this.pid);

  /// Where it was asked to start.
  final String? directory;
  @override
  final int pid;
  final _output = StreamController<Uint8List>();
  final _exit = Completer<void>();
  final written = StringBuffer();
  bool killed = false;

  void print(String text) => _output.add(utf8.encode(text));
  void exit() => _exit.complete();

  @override
  Stream<List<int>> get output => _output.stream;
  @override
  Future<void> get exited => _exit.future;
  @override
  void write(String data) => written.write(data);
  @override
  void resize(int rows, int columns) {}
  @override
  void kill() => killed = true;
}

const _url = 'https://github.com/ImAvafe/gitty/issues/1';

void main() {
  final shells = <_FakeShell>[];
  // The program running in a shell, by its pid.
  final running = <int, String>{};
  final saved = Directory.systemTemp.createTempSync('gitty-terminal');
  store.testFile = File('${saved.path}/gitty.json');
  tearDownAll(() => saved.deleteSync(recursive: true));

  setUp(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in ['gitty/native', 'window_manager']) {
      messenger.setMockMethodCallHandler(
        MethodChannel(name),
        (_) async => null,
      );
    }
    shells.clear();
    startShell = (directory) {
      shells.add(_FakeShell(directory, shells.length + 1));
      return shells.last;
    };
    running.clear();
    runningProgram = (pid) async => running[pid];
    confirmation.value = null;
    workingDirectories = (pids) async => {
      for (final pid in pids) pid: '/folder/$pid',
    };
    // A timer of a test's own would be left pending.
    terminals.autosave = null;
    final file = File('${saved.path}/terminals.json');
    if (file.existsSync()) file.deleteSync();
    terminals.reset();
    final repo = RepoId.of('ImAvafe/gitty');
    repositories.list.value = [
      Repository(
        id: repo,
        name: 'gitty',
        nameWithOwner: 'ImAvafe/gitty',
        repositoryId: 'R1',
        projectId: 'P1',
        favorite: true,
        statuses: const [
          StatusOption(id: '1', name: 'Todo'),
          StatusOption(id: '2', name: 'Done'),
        ],
      ),
      Repository(
        id: RepoId.of('ImAvafe/site'),
        name: 'site',
        nameWithOwner: 'ImAvafe/site',
        repositoryId: 'R2',
        projectId: 'P2',
        favorite: false,
        statuses: const [StatusOption(id: '1', name: 'Todo')],
      ),
    ];
    issues.list.value = [
      Issue(
        id: const IssueId(1),
        repo: repo,
        title: 'Add a terminal pane',
        status: 'Todo',
        assignedToMe: false,
        url: _url,
        kind: ItemKind.issue,
        itemId: 'I1',
        contentId: 'C1',
      ),
    ];
    userState.user.value = const User(login: 'ImAvafe', id: 'U1');
    userState.signIn.value = const SignedIn();
    navigation.selected.value = FavoriteNav(repo);
  });
  tearDown(terminals.reset);

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const GittyApp());
    await tester.pump();
  }

  Future<void> chord(
    WidgetTester tester,
    LogicalKeyboardKey modifier,
    LogicalKeyboardKey key,
  ) async {
    await tester.sendKeyDownEvent(modifier);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(modifier);
    await tester.pumpAndSettle();
  }

  testWidgets('Control-` shows the terminal and hides it, its shell kept', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byType(TerminalPane), findsNothing);
    await chord(
      tester,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.backquote,
    );
    expect(find.byType(TerminalPane), findsOneWidget);
    await chord(
      tester,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.backquote,
    );
    expect(find.byType(TerminalPane), findsNothing);
    expect(shells, hasLength(1));
    expect(shells.single.killed, isFalse);
    expect(shells.single.written.toString(), isEmpty);
  });

  testWidgets("a shell's bytes show on its screen", (tester) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    shells.single.print('hello from the shell');
    await tester.pumpAndSettle();
    final screen = terminals.selected.value!.terminal.buffer.getText();
    expect(screen, contains('hello from the shell'));
  });

  testWidgets('what Claude Code draws lands where it should', (tester) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    final terminal = terminals.selected.value!.terminal;
    // A row alone goes to that row's start; xterm 4.0.0 went to the top left.
    shells.single.print('\x1b[2J\x1b[3;5Hthree\x1b[4Hfour\x1b[Hone');
    await tester.pumpAndSettle();
    String row(int y) =>
        terminal.buffer.lines[terminal.buffer.scrollBack + y].getText();
    expect(row(0).trimRight(), 'one');
    expect(row(2).trim(), 'three');
    expect(row(3).trimRight(), 'four');

    // 22 ends bold as well as faint, and setting up the keyboard isn't a
    // text style.
    shells.single.print('\x1b[2J\x1b[H\x1b[1m\x1b[22ma\x1b[>4;2mb');
    await tester.pumpAndSettle();
    final line = terminal.buffer.lines[terminal.buffer.scrollBack];
    const styles = CellAttr.bold | CellAttr.faint | CellAttr.underline;
    expect(line.getText().trimRight(), 'ab');
    expect(line.getAttributes(0) & styles, 0);
    expect(line.getAttributes(1) & styles, 0);
  });

  testWidgets('the wheel scrolls a program that takes the mouse', (
    tester,
  ) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    shells.single.print('\x1b[?1049h\x1b[?1000h\x1b[?1006h');
    await tester.pumpAndSettle();
    shells.single.written.clear();
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    mouse.hover(tester.getCenter(find.byType(TerminalView)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -60)));
    await tester.pumpAndSettle();
    expect(shells.single.written.toString(), startsWith('\x1b[<64;'));
    shells.single.written.clear();
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 60)));
    await tester.pumpAndSettle();
    expect(shells.single.written.toString(), startsWith('\x1b[<65;'));
  });

  testWidgets('Control-` hides the terminal when the focus is elsewhere, or '
      'its shell failed to start', (tester) async {
    await pump(tester);
    Future<void> toggle() => chord(
      tester,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.backquote,
    );
    await toggle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await toggle();
    expect(find.byType(TerminalPane), findsNothing);

    terminals.reset();
    startShell = (_) => throw StateError('no shell');
    await toggle();
    expect(find.byType(TerminalPane), findsOneWidget);
    await toggle();
    expect(find.byType(TerminalPane), findsNothing);
  });

  testWidgets('Command-T and Command-W open and close tabs; the last one, or '
      'its shell exiting, hides the pane', (tester) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    await chord(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.keyT);
    expect(terminals.tabs.value, hasLength(2));
    await chord(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.keyW);
    expect(terminals.tabs.value, hasLength(1));
    expect(shells.last.killed, isTrue);
    shells.first.exit();
    await tester.pumpAndSettle();
    expect(terminals.tabs.value, isEmpty);
    expect(find.byType(TerminalPane), findsNothing);
  });

  testWidgets('a card dragged into the terminal pastes its link and stays', (
    tester,
  ) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(
      tester.getCenter(find.text('Add a terminal pane')),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(0, 30));
    await tester.pump();
    // Straight down, under the card's own column.
    final pane = tester.getRect(find.byType(TerminalPane));
    final card = tester.getCenter(find.text('Add a terminal pane').first);
    await drag.moveTo(Offset(card.dx, pane.center.dy));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(shells.single.written.toString(), '$_url ');
    expect(issues.list.value.single.status, 'Todo');
  });

  testWidgets('Command and a number go to that tab', (tester) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    terminals.add();
    await tester.pumpAndSettle();
    final tabs = terminals.tabs.value;
    Future<void> command(LogicalKeyboardKey digit) =>
        chord(tester, LogicalKeyboardKey.metaLeft, digit);
    await command(LogicalKeyboardKey.digit1);
    expect(terminals.selected.value, tabs[0]);
    await command(LogicalKeyboardKey.digit2);
    expect(terminals.selected.value, tabs[1]);
    // No tab there.
    await command(LogicalKeyboardKey.digit5);
    expect(terminals.selected.value, tabs[1]);
    expect(shells.map((s) => s.written.toString()).join(), isEmpty);
  });

  testWidgets('a click outside the pane stops it taking keys; it stays shown', (
    tester,
  ) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    final tab = terminals.selected.value!;
    expect(tab.focus.hasFocus, isTrue);
    await tester.tapAt(
      tester.getCenter(find.text('Add a terminal pane')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.byType(TerminalPane), findsOneWidget);
    expect(tab.focus.hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(shells.single.written.toString(), isEmpty);
  });

  testWidgets('Shift-Return adds a new line, not running the command', (
    tester,
  ) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    await chord(tester, LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.enter);
    expect(shells.single.written.toString(), '\x1b\r');
  });

  testWidgets('closing a tab with a program running asks first', (
    tester,
  ) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    running[shells.single.pid] = 'vim';
    Future<void> close() =>
        chord(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.keyW);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await close();
    expect(find.textContaining('vim is still running'), findsOneWidget);
    await press(LogicalKeyboardKey.escape);
    expect(confirmation.value, isNull);
    expect(terminals.tabs.value, hasLength(1));
    expect(terminals.selected.value!.focus.hasFocus, isTrue);

    await close();
    await press(LogicalKeyboardKey.enter);
    expect(terminals.tabs.value, isEmpty);
    expect(shells.single.killed, isTrue);
    expect(shells.single.written.toString(), isEmpty);
  });

  testWidgets('each project has its own tabs, its shells left running; the '
      'Inbox has none', (tester) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    await terminals.add();
    final first = terminals.tabs.value;
    expect(first, hasLength(2));

    navigation.selected.value = RepositoryNav(RepoId.of('ImAvafe/site'));
    await tester.pumpAndSettle();
    expect(terminals.tabs.value, hasLength(1));
    expect(first, isNot(contains(terminals.selected.value)));
    expect(shells.where((s) => s.killed), isEmpty);

    navigation.selected.value = const InboxNav();
    await tester.pumpAndSettle();
    expect(find.byType(TerminalPane), findsNothing);
    await chord(
      tester,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.backquote,
    );
    expect(find.byType(TerminalPane), findsNothing);

    navigation.selected.value = FavoriteNav(RepoId.of('ImAvafe/gitty'));
    await tester.pumpAndSettle();
    expect(terminals.tabs.value, first);
    expect(shells, hasLength(3));
  });

  testWidgets('tabs come back after a restart, with their folders and old '
      'output', (tester) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    shells.single.print('\x1b[31mred\x1b[0m words\r\nprompt % ');
    terminals.add();
    await tester.pumpAndSettle();
    terminals.select(terminals.tabs.value.first);
    await tester.runAsync(terminals.save);

    terminals.reset();
    shells.clear();
    await tester.pumpAndSettle();
    terminals.show();
    await tester.pumpAndSettle();
    expect([for (final s in shells) s.directory], ['/folder/1', '/folder/2']);
    final tab = terminals.tabs.value.first;
    expect(terminals.selected.value, tab);
    final screen = tab.terminal.buffer.getText();
    expect(screen, contains('red words'));
    expect(screen, isNot(contains('prompt %')));
    final line = tab.terminal.mainBuffer.lines[0];
    expect(line.getForeground(0), isNot(line.getForeground(4)));
  });

  testWidgets("closing a project's last tab forgets its output, not its "
      'folder', (tester) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    shells.single.print('old\r\n');
    await tester.pumpAndSettle();
    await tester.runAsync(terminals.save);
    terminals.close(terminals.tabs.value.single);
    await tester.pumpAndSettle();
    // In this run, and the next.
    terminals.show();
    await tester.pumpAndSettle();
    expect(shells.last.directory, '/folder/1');
    terminals.close(terminals.tabs.value.single);
    await tester.pumpAndSettle();
    terminals.reset();
    terminals.show();
    await tester.pumpAndSettle();
    expect(shells.last.directory, '/folder/1');
    final screen = terminals.tabs.value.single.terminal.buffer.getText();
    expect(screen, isNot(contains('old')));
  });

  testWidgets('a new tab starts in the folder the selected one is in', (
    tester,
  ) async {
    await pump(tester);
    terminals.show();
    await tester.pumpAndSettle();
    expect(shells.single.directory, isNull);
    await chord(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.keyT);
    expect([for (final s in shells) s.directory], [null, '/folder/1']);
    // The project's other tabs, and new ones of its next run, follow it.
    await tester.runAsync(terminals.save);
    terminals.reset();
    terminals.add();
    await tester.pumpAndSettle();
    expect(shells.last.directory, '/folder/2');
  });

  test('a link the shell would take apart is quoted', () {
    expect(shellWord(_url), _url);
    expect(
      shellWord('https://github.com/users/a/projects/9?pane=issue&itemId=3'),
      "'https://github.com/users/a/projects/9?pane=issue&itemId=3'",
    );
    expect(shellWord("a'b"), r"'a'\''b'");
  });

  test('what a sandboxed GitDash saved is copied over, once', () {
    final old = File('${saved.path}/old.json')..writeAsStringSync('old');
    final path = File('${saved.path}/new/gitty.json');
    store.migrate(old, path);
    expect(path.readAsStringSync(), 'old');
    path.writeAsStringSync('newer');
    store.migrate(old, path);
    expect(path.readAsStringSync(), 'newer');
  });

  test("what GitDash saved is copied to Gitty's directory, once", () {
    final old = Directory('${saved.path}/io.github.imavafe.GitDash')
      ..createSync();
    File('${old.path}/gitdash.json').writeAsStringSync('boards');
    File('${old.path}/terminals.json').writeAsStringSync('tabs');
    final path = File('${saved.path}/io.github.imavafe.Gitty/gitty.json');
    store.migrateDirectory(old, path);
    expect(path.readAsStringSync(), 'boards');
    expect(
      File('${path.parent.path}/terminals.json').readAsStringSync(),
      'tabs',
    );
    File('${path.parent.path}/terminals.json').deleteSync();
    store.migrateDirectory(old, path);
    expect(File('${path.parent.path}/terminals.json').existsSync(), isFalse);
  });
}
