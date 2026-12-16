// Clicks and keys on the interface, with the screenshots' sample data:
// menus and modals closing, deletions asking first, copying links,
// Return and Shift-Return submitting, the sidebar's edge.
library;

import 'dart:async';
import 'dart:io';

import 'package:code_forge/code_forge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitdash/app.dart';
import 'package:gitdash/github/api.dart';
import 'package:gitdash/github/details.dart';
import 'package:gitdash/github/docs.dart';
import 'package:gitdash/state/docs.dart';
import 'package:gitdash/ui/docs_sidebar.dart';
import 'package:gitdash/ui/confirm_modal.dart';
import 'package:gitdash/ui/markdown.dart';
import 'package:gitdash/state/issue_view.dart';
import 'package:gitdash/state/issues.dart';
import 'package:gitdash/state/navigation.dart';
import 'package:gitdash/state/repositories.dart';
import 'package:gitdash/state/search.dart';
import 'package:gitdash/ui/task_modal.dart';
import 'package:gitdash/state/store.dart' as store;
import 'package:gitdash/state/user.dart';
import 'package:gitdash/ui/icon.dart';
import 'package:gitdash/ui/sidebar.dart';
import 'package:gitdash/ui/task.dart';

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
  repositories.inbox.value = Repository.inbox('PI').copyWith(
    statusField: 'F',
    statuses: const [
      StatusOption(id: '1', name: 'Todo'),
      StatusOption(id: '3', name: 'Done'),
    ],
  );
  Issue draft(String title, String status) => Issue(
    id: IssueId(++n),
    repo: RepoId.inbox,
    title: title,
    status: status,
    assignedToMe: false,
    url: 'https://github.com/users/ImAvafe/projects/9?pane=issue&itemId=$n',
    kind: ItemKind.draftIssue,
    itemId: 'I$n',
    contentId: 'D$n',
  );
  issues.list.value = [
    ...issues.list.value,
    draft('Try a menu bar timer', 'Todo'),
    draft('Sketch the Inbox icon', noStatus),
    draft('Read the Projects API docs', 'Done'),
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

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(const GitDashApp());
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  String? clipboard;
  final saved = Directory.systemTemp.createTempSync('gitdash-test');
  // Saving goes to a file of the test's, not the user's.
  store.testFile = File('${saved.path}/gitdash.json');
  tearDownAll(() => saved.deleteSync(recursive: true));
  setUpAll(() async {
    await _loadFonts();
    // code_forge loads its icon fonts each time an editor mounts, and the
    // engine's fonts-changed notice that follows would land after a test
    // ends, as a frame still pending: the app's own fonts are in already.
    SystemChannels.system.setMessageHandler((_) async => null);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in ['gitdash/native', 'window_manager']) {
      messenger.setMockMethodCallHandler(
        MethodChannel(name),
        (_) async => null,
      );
    }
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
  });
  setUp(() {
    clipboard = null;
    issueView.open.value = null;
    taskRequest.value = null;
  });

  Future<void> openIssue(WidgetTester tester) async {
    issueView.open.value = CardShown(const IssueId(1));
    issueView.details.value = Ready(_details());
    await tester.pump();
  }

  final closeButton = find.byKey(const ValueKey('issue-close'));

  testWidgets('a menu closes on a click beside it', (tester) async {
    _seed();
    await _pump(tester);
    await tester.tap(find.text('ImAvafe').first);
    await tester.pump();
    expect(find.text('Sign out'), findsOneWidget);
    await tester.tapAt(const Offset(1500, 900));
    await tester.pump();
    expect(find.text('Sign out'), findsNothing);
  });

  testWidgets('the issue modal closes on a click beside it', (tester) async {
    _seed();
    await _pump(tester);
    await openIssue(tester);
    expect(closeButton, findsOneWidget);
    await tester.tapAt(const Offset(200, 900));
    await tester.pump();
    expect(closeButton, findsNothing);
  });

  testWidgets('a click beside a menu in the modal closes the menu, the next '
      'the modal', (tester) async {
    _seed();
    await _pump(tester);
    await openIssue(tester);
    await tester.tap(find.text('In Progress').last);
    await tester.pump();
    expect(find.text('Todo'), findsNWidgets(2));
    await tester.tapAt(const Offset(200, 900));
    await tester.pump();
    expect(find.text('Todo'), findsOneWidget);
    expect(closeButton, findsOneWidget);
    await tester.tapAt(const Offset(200, 900));
    await tester.pump();
    expect(closeButton, findsNothing);
  });

  testWidgets('New and Add issue open the task modal', (tester) async {
    _seed();
    await _pump(tester);
    await tester.tap(find.text('New'));
    await tester.pump();
    final title = find.byKey(const ValueKey('task-title'));
    expect(title, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('task-close')));
    await tester.pump();
    expect(title, findsNothing);

    await tester.tap(find.text('Add issue').first);
    await tester.pump();
    expect(taskRequest.value?.status, 'Todo');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(title, findsNothing);
  });

  testWidgets('Command-N opens a new task', (tester) async {
    _seed();
    await _pump(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    expect(find.byKey(const ValueKey('task-title')), findsOneWidget);
    expect(taskRequest.value?.repo, RepoId.of('ImAvafe/gitdash'));
  });

  testWidgets('Tab goes through the task modal', (tester) async {
    _seed();
    await _pump(tester);
    newTask();
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('task-title')), 'Tabbed');
    await tester.pump();

    /// Which of the modal's keyed parts holds the focus.
    String? focused() {
      final context = FocusManager.instance.primaryFocus?.context;
      String? name;
      context?.visitAncestorElements((e) {
        if (e.widget.key case ValueKey<String>(:final value)) name = value;
        return name == null;
      });
      return name;
    }

    final order = <String?>[focused()];
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      order.add(focused());
    }
    expect(order, [
      'task-title',
      'task-body',
      'task-repository',
      'task-status',
      'task-assignees',
      'task-close',
      'task-add',
    ]);

    // Back to the status chip: Return opens its menu, Escape closes it and
    // the chip keeps the focus.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(focused(), 'task-status');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('In Progress'), findsNWidgets(2));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(focused(), 'task-status');
    expect(taskRequest.value, isNotNull);
  });

  testWidgets('Escape closes the open doc', (tester) async {
    _seed();
    await _pump(tester);
    final repo = RepoId.of('ImAvafe/gitdash');
    docs.opened.value = OpenDoc(Doc(repo: repo, path: 'README.md'));
    await tester.pump();
    newTask();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(docs.opened.value, isNotNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(docs.opened.value, isNull);
  });

  testWidgets('search lists the tasks GitHub finds', (tester) async {
    _seed();
    await _pump(tester);
    final fetch = search.fetch;
    addTearDown(() => search.fetch = fetch);
    final asked = <String>[];
    search.fetch = (text) async {
      asked.add(text);
      return {
        RepoId.inbox: const [
          Item(
            id: 'I10',
            kind: ItemKind.draftIssue,
            contentId: 'D10',
            title: 'Try a menu bar timer',
            status: 'Todo',
            assignees: [],
            repository: null,
            url: null,
          ),
        ],
      };
    };
    search.show();
    search.setQuery('tim');
    await tester.pump();
    expect(find.text('Searching GitHub…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(asked, ['tim']);
    expect(find.text('Try a menu bar timer'), findsOneWidget);
    search.close();
    search.setQuery('');
  });

  testWidgets('deleting a task asks first', (tester) async {
    _seed();
    await _pump(tester);
    const title = 'Drag cards between columns';
    await tester.tap(find.text(title), buttons: kSecondaryButton);
    await tester.pump();
    await tester.tap(find.text('Delete'));
    await tester.pump();
    expect(find.text('Delete “$title”?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    expect(find.text(title), findsOneWidget);

    await tester.tap(find.text(title), buttons: kSecondaryButton);
    await tester.pump();
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('confirm')));
    await tester.pump();
    expect(find.text(title), findsNothing);
  });

  testWidgets('Copy link and Command-C copy task links', (tester) async {
    _seed();
    await _pump(tester);
    const title = 'Remember the sidebar width';
    await tester.tap(find.text(title), buttons: kSecondaryButton);
    await tester.pump();
    await tester.tap(find.text('Copy link'));
    await tester.pump();
    expect(clipboard, 'https://github.com/ImAvafe/gitdash/issues/5');

    // Picked with Command-click.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.tap(find.text(title));
    await tester.tap(find.text('Drag cards between columns'));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    expect(
      clipboard,
      'https://github.com/ImAvafe/gitdash/issues/5\n'
      'https://github.com/ImAvafe/gitdash/issues/7',
    );

    // Nothing picked: the task under the pointer.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.text(title)));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    expect(clipboard, 'https://github.com/ImAvafe/gitdash/issues/5');
    await mouse.removePointer();
  });

  testWidgets('Return saves the title in the issue modal', (tester) async {
    _seed();
    await _pump(tester);
    await openIssue(tester);
    await tester.tap(find.text('Migrate from gitdash-rs').last);
    await tester.pump();
    await tester.enterText(find.byType(EditableText), 'Migrate to Flutter');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.byType(EditableText), findsNothing);
    expect(issues.find(const IssueId(1))?.title, 'Migrate to Flutter');
  });

  testWidgets('Shift-Return saves a comment being edited', (tester) async {
    _seed();
    await _pump(tester);
    await openIssue(tester);
    // code_forge's caret keeps frames coming: it never settles.
    await tester.pump(const Duration(milliseconds: 500));
    final editors = find.byType(MarkdownEditor);
    // The description and the new comment's box.
    expect(editors, findsNWidgets(2));
    // The comment's "more" button: the last small one (the sidebar's
    // repositories have theirs).
    await tester.tap(
      find
          .byWidgetPredicate(
            (w) => w is GitIcon && w.icon == Icons.more && w.size == 16,
          )
          .last,
    );
    await tester.pump();
    await tester.tap(find.text('Edit'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(editors, findsNWidgets(3));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump(const Duration(milliseconds: 500));
    expect(editors, findsNWidgets(2));
  });

  testWidgets("the sidebar's edge takes the mouse beside its line", (
    tester,
  ) async {
    _seed();
    await _pump(tester);
    // The sidebar is 256 wide: its line is at x 256.
    final start = const Offset(261, 600);
    await tester.dragFrom(start, const Offset(40, 0));
    await tester.pump();
    final sidebar = tester.getSize(find.byType(Sidebar));
    expect(sidebar.width, closeTo(296, 1));
  });

  testWidgets("a board card's circle opens it, not completes it", (
    tester,
  ) async {
    _seed();
    await _pump(tester);
    final card = find.ancestor(
      of: find.text('Remember the sidebar width'),
      matching: find.byType(TaskRow),
    );
    await tester.tap(
      find.descendant(of: card, matching: find.byType(StatusCircle)),
    );
    await tester.pump();
    expect(issues.find(const IssueId(5))?.status, 'In Progress');
    expect((issueView.open.value as CardShown?)?.id, const IssueId(5));
  });

  testWidgets('the Inbox lists its open drafts, not done ones; a circle '
      'completes one; its menu moves it to a board', (tester) async {
    _seed();
    navigation.selected.value = const InboxNav();
    await _pump(tester);
    expect(find.text('Try a menu bar timer'), findsOneWidget);
    expect(find.text('Sketch the Inbox icon'), findsOneWidget);
    expect(find.text('Read the Projects API docs'), findsNothing);
    // One list: no section titles, one add button.
    expect(find.text('Todo'), findsNothing);
    expect(find.text('Add task'), findsOneWidget);

    await tester.tap(
      find.text('Sketch the Inbox icon'),
      buttons: kSecondaryButton,
    );
    await tester.pump();
    expect(find.text('Move to'), findsOneWidget);
    expect(find.text('avafe.dev'), findsNWidgets(2));
    expect(find.text('Open on GitHub'), findsOneWidget);
    await tester.tap(find.text('Copy link'));
    await tester.pump();
    expect(
      clipboard,
      startsWith('https://github.com/users/ImAvafe/projects/9'),
    );

    const title = 'Try a menu bar timer';
    final row = find.ancestor(
      of: find.text(title),
      matching: find.byType(TaskRow),
    );
    await tester.tap(
      find.descendant(of: row, matching: find.byType(StatusCircle)),
    );
    await tester.pump();
    expect(find.text(title), findsNothing);
    final done = issues.list.value.where((i) => i.title == title).single;
    expect(done.status, 'Done');
  });

  testWidgets('Command-Z undoes a move or a rename; Command-Shift-Z redoes '
      'it', (tester) async {
    _seed();
    await _pump(tester);
    List<String> column(String status) => [
      for (final i in issues.list.value)
        if (i.repo == RepoId.of('ImAvafe/gitdash') && i.status == status)
          i.title,
    ];
    Future<void> press({bool shift = false}) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
    }

    final todo = column('Todo');
    // The middle card of Todo, to the end of Done.
    issues.setStatus(const IssueId(3), 'Done');
    issues.rename(const IssueId(2), 'Notify on mentions');
    await tester.pump();
    expect(column('Todo'), isNot(todo));

    await press();
    expect(issues.find(const IssueId(2))?.title, contains('Notifications'));
    await press();
    expect(column('Todo'), todo);
    expect(column('Done').length, 2);

    await press(shift: true);
    expect(column('Done').last, 'Keyboard shortcuts for moving cards');
    await press(shift: true);
    expect(issues.find(const IssueId(2))?.title, 'Notify on mentions');
  });

  testWidgets('a repository is renamed, the repository keeping its name', (
    tester,
  ) async {
    _seed();
    await _pump(tester);
    await tester.tap(find.text('avafe.dev'), buttons: kSecondaryButton);
    await tester.pump();
    await tester.tap(find.text('Rename'));
    await tester.pump();
    await tester.enterText(find.byType(EditableText), 'Website');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('Website'), findsOneWidget);
    expect(find.text('avafe.dev'), findsNothing);
    final repo = repositories.find(RepoId.of('ImAvafe/avafe.dev'))!;
    expect(repo.nameWithOwner, 'ImAvafe/avafe.dev');
    expect(repo.label, 'Website');

    // A blank name gives it its own back.
    repositories.rename(repo.id, ' ');
    await tester.pump();
    expect(find.text('avafe.dev'), findsOneWidget);
  });

  testWidgets("a new task's title wraps while it is typed", (tester) async {
    _seed();
    await _pump(tester);
    await tester.tap(find.text('Add issue').first);
    await tester.pump();
    final title = find.byKey(const ValueKey('task-title'));
    await tester.enterText(title, 'word ' * 60);
    await tester.pump();
    expect(tester.getSize(title).height, greaterThan(48));
  });

  testWidgets('nothing scrolls past its ends (no rubber band)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    _seed();
    await _pump(tester);
    await openIssue(tester);
    final scrollables = tester.stateList<ScrollableState>(
      find.byType(Scrollable),
    );
    expect(scrollables, isNotEmpty);
    for (final s in scrollables) {
      ScrollPhysics? physics = s.position.physics;
      while (physics != null) {
        expect(physics, isNot(isA<BouncingScrollPhysics>()));
        physics = physics.parent;
      }
    }
    debugDefaultTargetPlatformOverride = null;
  });

  test('a typed repository name becomes the one GitHub gives', () {
    expect(repositoryName('my new repo'), 'my-new-repo');
    expect(repositoryName('  notes!  '), 'notes');
    expect(repositoryName('a.b_c-d'), 'a.b_c-d');
    expect(repositoryName(' ?! '), isNull);
  });

  testWidgets('the add-repository modal offers to create a new one', (
    tester,
  ) async {
    _seed();
    await _pump(tester);
    repositories.available.value = const [
      RepositoryRef(
        id: 'R1',
        nameWithOwner: 'ImAvafe/gitdash',
        isPrivate: false,
        ownerId: 'U1',
        ownerKind: 'User',
      ),
    ];
    repositories.pickerOpen.value = true;
    await tester.pump();
    await tester.enterText(find.byType(EditableText), 'my new repo');
    await tester.pump();
    expect(find.text('Create ImAvafe/my-new-repo'), findsOneWidget);
    // The only row: highlighted.
    expect(find.text('Create repository'), findsOneWidget);

    await tester.enterText(find.byType(EditableText), 'gitdash');
    await tester.pump();
    expect(find.textContaining('Create '), findsNothing);
    repositories.pickerOpen.value = false;
    await tester.pump();
  });

  testWidgets('Add assignee lists people once they load', (tester) async {
    _seed();
    issueView.assignable.value = null;
    issueView.open.value = CardShown(const IssueId(1));
    issueView.details.value = Ready(_details());
    await _pump(tester);
    await tester.tap(find.text('Add assignee'));
    await tester.pump();
    expect(find.text('Loading…'), findsOneWidget);

    issueView.assignable.value = const [
      Person(id: 'U9', login: 'newcomer', avatarUrl: ''),
    ];
    await tester.pump();
    await tester.pump();
    expect(find.text('newcomer'), findsOneWidget);
    issueView.open.value = null;
    await tester.pump();
  });

  test('loading docs finishes, so creating and deleting go on', () async {
    final repo = RepoId.of('ImAvafe/gitdash');
    await docs.load(repo).timeout(const Duration(seconds: 1));
    // Again, once the first is done with.
    await docs.load(repo).timeout(const Duration(seconds: 1));
  });

  testWidgets('a new doc shows before GitHub answers, and goes if refused', (
    tester,
  ) async {
    _seed();
    final repo = RepoId.of('ImAvafe/gitdash');
    navigation.selected.value = RepositoryNav(repo);
    docs.trees.value = {
      repo: const DocsLoaded(DocsTree(branch: 'main', paths: ['a.md'])),
    };
    final commit = docs.commitNew;
    addTearDown(() => docs.commitNew = commit);
    final answers = <Completer<String>>[];
    docs.commitNew = (_, _, _) {
      answers.add(Completer<String>());
      return answers.last.future;
    };
    await _pump(tester);

    docs.create(repo, 'new.md');
    await tester.pump();
    await tester.pump();
    expect(find.text('new.md'), findsWidgets);
    expect(docs.opened.value?.source, isNotNull);
    answers.last.complete('abc');
    await tester.pump();
    await tester.pump();
    expect(docs.opened.value?.headOid, 'abc');

    docs.create(repo, 'refused.md');
    await tester.pump();
    await tester.pump();
    expect(find.text('refused.md'), findsWidgets);
    answers.last.completeError('no');
    await tester.pump();
    await tester.pump();
    expect(find.text('refused.md'), findsNothing);
    expect(docs.opened.value, isNull);
    repositories.error.value = null;
  });

  testWidgets('the docs sidebar resizes by its edge', (tester) async {
    _seed();
    navigation.selected.value = RepositoryNav(RepoId.of('ImAvafe/gitdash'));
    await _pump(tester);
    double width() => tester.getSize(find.byType(DocsSidebar)).width;
    final handle = find.byKey(const ValueKey('docs-resize'));
    expect(width(), 256);
    await tester.drag(handle, const Offset(-60, 0));
    await tester.pump();
    expect(width(), 316);
    await tester.drag(handle, const Offset(-500, 0));
    await tester.pump();
    expect(width(), 400);
    await tester.drag(handle, const Offset(500, 0));
    await tester.pump();
    expect(width(), 200);
  });

  testWidgets('folders without docs show too', (tester) async {
    _seed();
    final repo = RepoId.of('ImAvafe/gitdash');
    navigation.selected.value = RepositoryNav(repo);
    docs.trees.value = {
      repo: const DocsLoaded(
        DocsTree(
          branch: 'main',
          paths: ['README.md', 'docs/guide.md'],
          others: ['LICENSE', 'lib/ui/menu.dart'],
        ),
      ),
    };
    await _pump(tester);
    // Docs, then folders with docs, then those without.
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('README.md'), lessThan(top('docs')));
    expect(top('docs'), lessThan(top('lib')));
    // A folder counts the docs under it; one without any shows no count.
    expect(find.text('1'), findsWidgets);
    expect(find.text('0'), findsNothing);
    // Only those with docs start open.
    expect(find.text('guide.md'), findsOneWidget);
    expect(find.text('lib'), findsOneWidget);
    expect(find.text('ui'), findsNothing);
    await tester.tap(find.text('lib'));
    await tester.pump();
    expect(find.text('ui'), findsOneWidget);
    await tester.tap(find.text('ui'));
    await tester.pump();

    // Other files show, and open on GitHub.
    final opened = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    const channel = MethodChannel('gitdash/native');
    messenger.setMockMethodCallHandler(channel, (call) async {
      opened.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.tap(find.text('menu.dart'));
    await tester.pump();
    expect(opened, [
      'https://github.com/ImAvafe/gitdash/blob/main/lib/ui/menu.dart',
    ]);
    expect(docs.opened.value, isNull);

    // Deleting one names only itself.
    await tester.tap(find.text('LICENSE'), buttons: kSecondaryButton);
    await tester.pump();
    await tester.tap(find.text('Delete'));
    // It loads the tree anew first.
    await tester.pumpAndSettle();
    expect(find.textContaining('Deletes LICENSE from main'), findsOneWidget);
    confirmation.value = null;
    await tester.pump();
  });

  testWidgets('a right click in the docs tree makes a folder', (tester) async {
    _seed();
    final gitdash = RepoId.of('ImAvafe/gitdash');
    navigation.selected.value = RepositoryNav(gitdash);
    docs.trees.value = {
      gitdash: const DocsLoaded(
        DocsTree(branch: 'main', paths: ['docs/guide.md']),
      ),
    };
    await _pump(tester);
    await tester.tap(find.text('guide.md'), buttons: kSecondaryButton);
    await tester.pump();
    expect(find.text('New document'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    await tester.tap(find.text('New folder'));
    await tester.pump();
    expect(find.text('In docs.'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).last, 'design');
    await tester.tap(find.byKey(const ValueKey('create')));
    await tester.pump();
    expect(find.text('design'), findsOneWidget);
    expect(docs.newFolders.value[gitdash], {'docs/design'});
    docs.newFolders.value = const {};
    await tester.pump();
  });

  testWidgets('docs open from their sidebar; Command-S asks for a commit '
      'message', (tester) async {
    _seed();
    final gitdash = RepoId.of('ImAvafe/gitdash');
    navigation.selected.value = RepositoryNav(gitdash);
    docs.trees.value = {
      gitdash: const DocsLoaded(
        DocsTree(branch: 'main', paths: ['README.md', 'docs/guide.md']),
      ),
    };
    await _pump(tester);
    expect(find.text('README.md'), findsOneWidget);
    // Folders start open; a press closes one.
    expect(find.text('guide.md'), findsOneWidget);
    await tester.tap(find.text('docs'));
    await tester.pump();
    expect(find.text('guide.md'), findsNothing);
    await tester.tap(find.text('docs'));
    await tester.pump();

    // As if read from GitHub.
    docs.opened.value = OpenDoc(Doc(repo: gitdash, path: 'docs/guide.md'))
      ..branch = 'main'
      ..saved = '# Guide\n'
      ..headOid = 'abc'
      ..source = (CodeForgeController()..text = '# Guide\n');
    await tester.pump();
    expect(find.text('Save'), findsOneWidget);

    Future<void> commandS() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
    }

    // Nothing to commit yet.
    await commandS();
    expect(find.text('Commit changes'), findsNothing);

    // Command-E shows the source to edit.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    expect(docs.editing.value, isTrue);
    docs.shown()!.source!.text = '# Guide two\n';
    docs.edited();
    await tester.pump();
    expect(docs.dirty.value, isTrue);
    expect(find.text('Unsaved'), findsOneWidget);

    await commandS();
    expect(find.text('Commit changes'), findsOneWidget);
    expect(find.text('Update docs/guide.md'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('Commit changes'), findsNothing);

    // Back to the board asks before dropping the edit.
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is GitIcon && w.icon == Icons.chevronLeft,
      ),
    );
    await tester.pump();
    expect(find.text('Discard changes to guide.md?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pump();
    expect(docs.opened.value, isNull);
    docs.trees.value = const {};
  });
}
