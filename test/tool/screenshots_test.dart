// Renders 1920×1080 screenshots of the interface with sample data, for
// reviewing it against Figma without signing in. It writes them only when
// asked: `SCREENSHOTS=1 flutter test test/tool/screenshots_test.dart`
// (into build/screenshots/).
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:code_forge/code_forge.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitdash/app.dart';
import 'package:gitdash/github/api.dart';
import 'package:gitdash/github/details.dart';
import 'package:gitdash/github/docs.dart';
import 'package:gitdash/state/docs.dart';
import 'package:gitdash/state/issue_view.dart';
import 'package:gitdash/state/issues.dart';
import 'package:gitdash/state/navigation.dart';
import 'package:gitdash/state/preferences.dart';
import 'package:gitdash/state/repositories.dart';
import 'package:gitdash/state/search.dart';
import 'package:gitdash/state/terminal.dart';
import 'package:gitdash/ui/task_modal.dart';
import 'package:gitdash/state/user.dart';
import 'package:gitdash/ui/confirm_modal.dart';

final _skip = !Platform.environment.containsKey('SCREENSHOTS');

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
  final gitdash = RepoId.of('ImAvafe/gitdash');
  final site = RepoId.of('ImAvafe/avafe.dev');
  repositories.list.value = [
    Repository(
      id: gitdash,
      name: 'gitdash',
      nameWithOwner: 'ImAvafe/gitdash',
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
        url: 'https://github.com/ImAvafe/gitdash/issues/$n',
        kind: ItemKind.issue,
        itemId: 'I$n',
        contentId: 'C$n',
      );
  issues.list.value = [
    issue(gitdash, 'Migrate from gitdash-rs', 'In Progress', me: true),
    issue(gitdash, 'Notifications for mentions and reviews', 'Todo'),
    issue(gitdash, 'Keyboard shortcuts for moving cards', 'Todo', me: true),
    issue(gitdash, 'Show pull requests on the board', 'Todo'),
    issue(gitdash, 'Remember the sidebar width', 'In Progress'),
    issue(gitdash, 'Sign in with GitHub (device flow)', 'Done'),
    issue(gitdash, 'Drag cards between columns', 'Done'),
    issue(site, 'Write the GitDash launch post', 'Todo', me: true),
    issue(site, 'Dark mode', 'Done'),
  ];
  userState.user.value = const User(login: 'ImAvafe', id: 'U1');
  userState.signIn.value = const SignedIn();
  navigation.selected.value = FavoriteNav(gitdash);
}

Details _details() {
  const me = Person(id: 'U1', login: 'ImAvafe', avatarUrl: '');
  const repo = RepositoryName(id: 'R1', nameWithOwner: 'ImAvafe/gitdash');
  SubIssue sub(int i, String title, String state) => SubIssue(
    id: 'S$i',
    title: title,
    url: 'https://github.com/ImAvafe/gitdash/issues/${10 + i}',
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

/// A terminal's shell, showing what one might.
class _SampleShell implements Shell {
  @override
  int? get pid => null;
  @override
  Stream<List<int>> get output => Stream.value(
    ('\x1b[32mavafe@mac\x1b[0m \x1b[34m~/Git/gitdash\x1b[0m % git status\r\n'
            'On branch main\r\n'
            'Changes not staged for commit:\r\n'
            '\t\x1b[31mmodified:   lib/ui/interface.dart\x1b[0m\r\n\r\n'
            '\x1b[32mavafe@mac\x1b[0m \x1b[34m~/Git/gitdash\x1b[0m % ')
        .codeUnits,
  );
  @override
  Future<void> get exited => Completer<void>().future;
  @override
  void write(String data) {}
  @override
  void resize(int rows, int columns) {}
  @override
  void kill() {}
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
    const RepaintBoundary(key: ValueKey('shot'), child: GitDashApp()),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The window and Keychain channels answer nothing here.
  setUpAll(() async {
    await _loadFonts();
    // code_forge loads its icon fonts each time an editor mounts, and the
    // engine's fonts-changed notice that follows would land after a test
    // ends, as a frame still pending: the app's own fonts are in already.
    SystemChannels.system.setMessageHandler((_) async => null);
    for (final name in ['gitdash/native', 'window_manager']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });

  testWidgets('screenshots', (tester) async {
    userState.signIn.value = const SignedOut();
    await _pump(tester);
    await _shot(tester, '1-sign-in');

    userState.signIn.value = const EnterCode(
      userCode: 'ABCD-1234',
      verificationUri: '',
    );
    await tester.pump();
    await _shot(tester, '2-enter-code');

    _seed();
    await tester.pump();
    await _shot(tester, '3-board');

    await tester.tap(find.text('ImAvafe').first);
    await tester.pump();
    await _shot(tester, '3b-profile-menu');
    await tester.tapAt(const Offset(1500, 900));
    await tester.pump();

    await tester.tap(find.text('avafe.dev'), buttons: kSecondaryButton);
    await tester.pump();
    await _shot(tester, '3c-repository-menu');
    await tester.tap(find.text('Rename'));
    await tester.pump();
    await _shot(tester, '3d-rename-repository');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    navigation.selected.value = const AssignedNav();
    await tester.pump();
    await _shot(tester, '4-assigned');

    navigation.selected.value = FavoriteNav(RepoId.of('ImAvafe/gitdash'));
    issueView.open.value = CardShown(const IssueId(1));
    issueView.details.value = Ready(_details());
    await tester.pump();
    await _shot(tester, '5-issue');
    issueView.open.value = null;

    newTask(repo: RepoId.of('ImAvafe/gitdash'), status: 'Todo');
    await tester.pump();
    await _shot(tester, '5b-new-task');
    taskRequest.value = null;

    search.show();
    search.setQuery('g');
    await tester.pump();
    await _shot(tester, '6-search');
    search.close();

    repositories.available.value = const [
      RepositoryRef(
        id: 'R1',
        nameWithOwner: 'ImAvafe/gitdash',
        isPrivate: false,
        ownerId: 'U1',
        ownerKind: 'User',
      ),
      RepositoryRef(
        id: 'R3',
        nameWithOwner: 'ImAvafe/notes',
        isPrivate: true,
        ownerId: 'U1',
        ownerKind: 'User',
      ),
      RepositoryRef(
        id: 'R2',
        nameWithOwner: 'ImAvafe/avafe.dev',
        isPrivate: false,
        ownerId: 'U1',
        ownerKind: 'User',
      ),
    ];
    repositories.pickerOpen.value = true;
    await tester.pump();
    await _shot(tester, '7-add-repository');
    await tester.enterText(find.byType(EditableText), 'dotfiles');
    await tester.pump();
    await _shot(tester, '7c-create-repository');
    repositories.pickerOpen.value = false;

    confirm(title: 'Delete “Remember the sidebar width”?', onConfirm: () {});
    await tester.pump();
    await _shot(tester, '7b-confirm-delete');
    confirmation.value = null;

    final gitdash = RepoId.of('ImAvafe/gitdash');
    docs.trees.value = {
      gitdash: const DocsLoaded(
        DocsTree(
          branch: 'main',
          paths: [
            'CONTRIBUTING.md',
            'README.md',
            'docs/architecture.md',
            'docs/design/sidebar.md',
            'docs/releasing.md',
          ],
        ),
      ),
    };
    await tester.pump();
    const source =
        '# Architecture\n\nGitDash talks to **GitHub** directly: no server '
        'of its own.\n\n## State\n\n- `state/` holds signals\n- `ui/` '
        'draws them\n\n> Keep GitHub the source of truth.\n';
    docs.opened.value =
        OpenDoc(Doc(repo: gitdash, path: 'docs/architecture.md'))
          ..branch = 'main'
          ..saved = source
          ..headOid = 'abc'
          ..source = (CodeForgeController()..text = source);
    docs.dirty.value = true;
    await tester.pump();
    await _shot(tester, '9-doc');
    docs.requestSave();
    await tester.pump();
    await _shot(tester, '9b-commit');
    docs.cancelCommit();
    docs.dirty.value = false;
    docs.opened.value = null;
    await tester.pump();

    startShell = (_) => _SampleShell();
    terminals.autosave = null;
    terminals.show();
    await tester.pumpAndSettle();
    await _shot(tester, '10-terminal');
    preferences.appearance.value = Appearance.dark;
    await tester.pumpAndSettle();
    await _shot(tester, '10b-terminal-dark');
    terminals.reset();
    await tester.pump();
    await _shot(tester, '8-board-dark');
  }, skip: _skip);
}
