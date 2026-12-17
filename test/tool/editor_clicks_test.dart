// Renders 1920×1080 screenshots of the interface with sample data, for
// reviewing it against Figma without signing in. It writes them only when
// asked: `SCREENSHOTS=1 flutter test test/tool/screenshots_test.dart`
// (into build/screenshots/).
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitty/app.dart';
import 'package:gitty/ui/markdown.dart';
import 'package:gitty/github/api.dart';
import 'package:gitty/github/details.dart';
import 'package:gitty/state/issue_view.dart';
import 'package:gitty/state/issues.dart';
import 'package:gitty/state/navigation.dart';
import 'package:gitty/state/repositories.dart';
import 'package:gitty/state/user.dart';

Future<void> _loadFonts() async {
  for (final (family, files) in [
    ('MonaSans', ['Regular', 'Medium']),
    ('RobotoMono', ['Regular', 'Medium']),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/$family-$f.ttf').readAsBytesSync(),
          ),
        ),
      );
    }
    await loader.load();
  }
}

String _ago(Duration d) => DateTime.now().toUtc().subtract(d).toIso8601String();

const _statuses = [
  StatusOption(id: '1', name: 'Todo'),
  StatusOption(id: '2', name: 'In Progress'),
  StatusOption(id: '3', name: 'Done'),
];

void _seed() {
  final gitty = RepoId.of('ImAvafe/gitty');
  final site = RepoId.of('ImAvafe/avafe.dev');
  repositories.list.value = [
    Repository(
      id: gitty,
      name: 'gitty',
      nameWithOwner: 'ImAvafe/gitty',
      repositoryId: 'R1',
      projectId: 'P1',
      favorite: true,
      statuses: _statuses,
    ),
    Repository(
      id: site,
      name: 'avafe.dev',
      nameWithOwner: 'ImAvafe/avafe.dev',
      repositoryId: 'R2',
      projectId: 'P2',
      favorite: false,
      statuses: _statuses,
    ),
  ];
  var n = 0;
  Issue issue(RepoId repo, String title, String status, {bool me = false}) =>
      Issue(
        id: IssueId(++n),
        repo: repo,
        title: title,
        status: status,
        assignedToMe: me,
        url: 'https://github.com/ImAvafe/gitty/issues/$n',
        kind: ItemKind.issue,
        itemId: 'I$n',
        contentId: 'C$n',
      );
  issues.list.value = [
    issue(gitty, 'Migrate from gitty-rs', 'In Progress', me: true),
    issue(gitty, 'Notifications for mentions and reviews', 'Todo'),
    issue(gitty, 'Keyboard shortcuts for moving cards', 'Todo', me: true),
    issue(gitty, 'Show pull requests on the board', 'Todo'),
    issue(gitty, 'Remember the sidebar width', 'In Progress'),
    issue(gitty, 'Sign in with GitHub (device flow)', 'Done'),
    issue(gitty, 'Drag cards between columns', 'Done'),
    issue(site, 'Write the Gitty launch post', 'Todo', me: true),
    issue(site, 'Dark mode', 'Done'),
  ];
  userState.user.value = const User(login: 'ImAvafe', id: 'U1');
  userState.signIn.value = const SignedIn();
  navigation.selected.value = FavoriteNav(gitty);
}

Details _details() {
  const me = Person(id: 'U1', login: 'ImAvafe', avatarUrl: '');
  const repo = RepositoryName(id: 'R1', nameWithOwner: 'ImAvafe/gitty');
  SubIssue sub(int i, String title, String state) => SubIssue(
    id: 'S$i',
    title: title,
    url: 'https://github.com/ImAvafe/gitty/issues/${10 + i}',
    state: state,
    repository: repo,
  );
  return Details(
    number: 1,
    body:
        'Migrate the entire interface and all logic from Rust to Flutter.\n\n'
        '- Use **Mix**, **Remix** and **Signals**\n'
        '- `window_manager` and `tray_manager` for the window and menu bar\n'
        '- Avoid package bloat',
    author: me,
    createdAt: _ago(const Duration(days: 3)),
    viewerCanUpdate: true,
    assignees: const [me],
    hasSubIssues: true,
    subIssues: [
      sub(1, 'Port the GitHub API and sign-in', 'CLOSED'),
      sub(2, 'Port the interface', 'OPEN'),
      sub(3, 'Menu bar icon', 'OPEN'),
    ],
    hasComments: true,
    comments: [
      Comment(
        id: 'K1',
        body: 'Matches the Figma file. Drag and drop works across columns.',
        createdAt: _ago(const Duration(hours: 2)),
        author: me,
        viewerCanUpdate: true,
        viewerCanDelete: true,
      ),
    ],
  );
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 300));
  final boundary = tester.renderObject(
    find.byKey(const ValueKey('shot')),
  ) as RenderRepaintBoundary;
  final image = await tester.runAsync(
    () async => boundary.toImage(pixelRatio: 1),
  );
  final bytes = await tester.runAsync(
    () async => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  Directory('build/screenshots').createSync(recursive: true);
  File('build/screenshots/$name.png')
      .writeAsBytesSync(bytes!.buffer.asUint8List());
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(
    const RepaintBoundary(key: ValueKey('shot'), child: GittyApp()),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await _loadFonts();
    // code_forge loads its icon fonts each time an editor mounts, and the
    // engine's fonts-changed notice that follows would land after a test
    // ends, as a frame still pending: the app's own fonts are in already.
    SystemChannels.system.setMessageHandler((_) async => null);
    for (final name in ['gitty/native', 'window_manager']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });

  testWidgets('clicks keep working around the editor', (tester) async {
    await _pump(tester);
    _seed();
    issueView.open.value = CardShown(const IssueId(1));
    issueView.details.value = Ready(_details());
    await tester.pump(const Duration(milliseconds: 500));
    final composer = find.byType(MarkdownEditor).last;
    final description = find.byType(MarkdownEditor).first;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    Future<void> click(
      Finder f, {
      int buttons = kPrimaryButton,
      Offset d = Offset.zero,
    }) async {
      final at = tester.getCenter(f) + d;
      await mouse.moveTo(at);
      await tester.pump();
      if (buttons == kPrimaryButton) {
        await mouse.down(at);
        await tester.pump(const Duration(milliseconds: 50));
        await mouse.up();
      } else {
        await tester.tapAt(at, buttons: buttons, kind: PointerDeviceKind.mouse);
      }
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> type(String text) async {
      for (final ch in text.split('')) {
        final state = tester.testTextInput.editingState ?? const {};
        final old = (state['text'] as String?) ?? '';
        final at = (state['selectionBase'] as int?) ?? old.length;
        final start = at < 0 ? old.length : at;
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: old.replaceRange(start, start, ch),
            selection: TextSelection.collapsed(offset: start + 1),
          ),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
    }

    await click(composer);
    await type('# Heading');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await type('- item one');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await type('two');
    for (var i = 0; i < 3; i++) {
      await click(description, d: const Offset(-100, 0));
      await type('more ');
      await click(description, buttons: kSecondaryButton);
      await click(composer);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await type('line');
    }
    // Drag-select across the description.
    final at = tester.getTopLeft(description) + const Offset(10, 10);
    await mouse.moveTo(at);
    await mouse.down(at);
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 1; i <= 10; i++) {
      await mouse.moveTo(at + Offset(30.0 * i, 12.0 * i));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await mouse.up();
    await tester.pump(const Duration(milliseconds: 600));
    // Hover around the modal.
    for (var y = 100.0; y < 1000; y += 50) {
      await mouse.moveTo(Offset(900, y));
      await tester.pump(const Duration(milliseconds: 16));
    }
    debugPrint('MARKDOWN: ${find.byType(MarkdownEditor).evaluate().length}');
    // The close button still closes the modal.
    final close = find.byKey(const ValueKey('issue-close'));
    expect(close, findsOneWidget);
    await _shot(tester, 'clicks');
    await click(close);
    await tester.pump(const Duration(milliseconds: 500));
    expect(issueView.open.value, isNull);
  });
}
