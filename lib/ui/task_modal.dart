/// Figma "TaskModal": a new task's title and description, then tags for
/// the repository it goes to (the Inbox for a draft), its Status and its
/// assignees. The sidebar's New, Command-N and the Add issue buttons open
/// it. Return
/// in the title (or Command-Return anywhere) adds it; Escape, dismiss or a
/// press beside it makes nothing.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../github/details.dart' show Person, assignableUsers;
import '../github/graphql.dart';
import '../state/issues.dart';
import '../state/navigation.dart';
import '../state/repositories.dart';
import '../state/user.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'icon.dart';
import 'menu.dart';
import 'modal.dart';
import 'profile.dart' show Avatar;
import 'task.dart' show StatusCircle;

/// Where the new task starts: the board and column chosen in the modal.
typedef TaskRequest = ({RepoId repo, String? status});

/// The task modal's request, while it is open.
final taskRequest = signal<TaskRequest?>(null);

/// Opens the task modal, on `repo`, or the board the page shows, or the
/// Inbox.
void newTask({RepoId? repo, String? status}) {
  final shown = untracked(() => navigation.selected.value.repository);
  final board = repo ?? shown ?? RepoId.inbox;
  taskRequest.value = (repo: board, status: status);
}

void _close() => taskRequest.value = null;

class TaskModal extends StatefulWidget {
  const TaskModal({super.key});

  @override
  State<TaskModal> createState() => _TaskModalState();
}

class _TaskModalState extends State<TaskModal> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  late RepoId _repo;
  late String _status;

  /// Who is chosen, and who can be (null until listed).
  var _assignees = <Person>[];
  List<Person>? _assignable;

  @override
  void initState() {
    super.initState();
    final request = taskRequest.peek()!;
    _setRepo(request.repo, request.status);
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Repository? get _board => untracked(() => repositories.find(_repo));

  List<String> get _statuses => [
    for (final s in _board?.statuses ?? const []) s.name,
  ];

  void _setRepo(RepoId repo, [String? status]) {
    _repo = repo;
    final wanted = status ?? (_statusChosen ? _status : null);
    _status = wanted == noStatus || _statuses.contains(wanted)
        ? wanted!
        : _statuses.firstOrNull ?? noStatus;
    _statusChosen = true;
    _assignees = [];
    _loadAssignable();
  }

  bool _statusChosen = false;

  /// A draft (in the Inbox) is only the user's to take.
  Future<void> _loadAssignable() async {
    final repo = _repo;
    final me = userState.user.peek();
    _assignable = repo == RepoId.inbox
        ? [if (me != null) Person(id: me.id, login: me.login, avatarUrl: '')]
        : null;
    final t = token;
    final board = _board;
    if (_assignable != null || t == null || board == null) return;
    try {
      final people = await assignableUsers(t, board.repositoryId);
      if (mounted && repo == _repo) setState(() => _assignable = people);
    } on GitHubError catch (e) {
      repositories.fail('Could not list who can be assigned: $e');
      if (mounted && repo == _repo) setState(() => _assignable = const []);
    }
  }

  void _submit() {
    // A title is one line, however it was pasted.
    final title = _title.text.replaceAll(RegExp(r'\s*\n\s*'), ' ').trim();
    if (title.isEmpty || taskRequest.peek() == null) return;
    issues.add(
      _repo,
      _status,
      title,
      body: _body.text.trim(),
      assignees: _assignees,
    );
    _close();
  }

  @override
  Widget build(BuildContext context) => ModalFrame(
    onClose: _close,
    width: 576,
    top: 128,
    border: true,
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): _submit,
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _submit,
      },
      child: FocusTraversalGroup(
        policy: _FieldStops(),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              GitTextField(
                key: const ValueKey('task-title'),
                controller: _title,
                hint: 'Task title',
                size: TwText.lg,
                weight: semibold,
                autofocus: true,
                maxLines: null,
                onSubmitted: (_) => _submit(),
                onEscape: _close,
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: GitTextField(
                  key: const ValueKey('task-body'),
                  controller: _body,
                  hint: 'Description',
                  size: TwText.sm,
                  maxLines: null,
                  onEscape: _close,
                ),
              ),
              const SizedBox(height: 4),
              _bar(),
            ],
          ),
        ),
      ),
    ),
  );

  /// The choices, then dismiss and add at the bottom right.
  Widget _bar() => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: 8,
    children: [
      Expanded(
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [_repoMenu(), _statusMenu(), _assigneeMenu()],
        ),
      ),
      PressableBox(
        key: const ValueKey('task-close'),
        mouseCursor: buttonCursor,
        onPress: _close,
        style: BoxStyler()
            .size(36, 36)
            .alignment(.center)
            .borderRadius(.all(TwRadius.lg()))
            .border(.all(.color(const Color(0x00000000))))
            .onHovered(.color(GD.secondary()))
            .onFocused(.border(.all(.color(GD.ring())))),
        child: const GitIcon(Icons.dismiss, color: GD.mutedForeground),
      ),
      ListenableBuilder(
        listenable: _title,
        builder: (context, _) {
          final ready = _title.text.trim().isNotEmpty;
          return Opacity(
            opacity: ready ? 1 : 0.6,
            child: PressableBox(
              key: const ValueKey('task-add'),
              enabled: ready,
              mouseCursor: ready ? buttonCursor : SystemMouseCursors.basic,
              onPress: _submit,
              style: BoxStyler()
                  .size(36, 36)
                  .alignment(.center)
                  .borderRadius(.all(TwRadius.lg()))
                  .color(GD.primary())
                  .border(.all(.color(const Color(0x00000000))))
                  .onFocused(.border(.all(.color(GD.ring())))),
              child: const GitIcon(
                Icons.arrowUp,
                size: 20,
                color: GD.primaryForeground,
              ),
            ),
          );
        },
      ),
    ],
  );

  Widget _repoMenu() => _Chip(
    key: const ValueKey('task-repository'),
    leading: const GitIcon(Icons.book, size: 16),
    label: _board?.title ?? '',
    entries: () => [
      for (final r in untracked(
        () => [
          ?repositories.inbox.value,
          ...repositories.list.value.where((r) => r.projectId != null),
        ],
      ))
        MenuItem(
          r.title,
          icon: r.isInbox ? Icons.inbox : Icons.book,
          checked: r.id == _repo,
          onSelect: () => setState(() => _setRepo(r.id)),
        ),
    ],
  );

  Widget _statusMenu() => _Chip(
    key: const ValueKey('task-status'),
    leading: StatusCircle(StatusKind.of(_status), size: 16),
    label: _status,
    entries: () => [
      for (final s in _statuses)
        MenuItem(
          s,
          checked: s == _status,
          onSelect: () => setState(() => _status = s),
        ),
    ],
  );

  Widget _assigneeMenu() => _Chip(
    key: const ValueKey('task-assignees'),
    onClear: _assignees.isEmpty ? null : () => setState(() => _assignees = []),
    leading: _assignees.isEmpty
        ? const GitIcon(Icons.person, size: 16)
        : Avatar(
            login: _assignees.first.login,
            url: _assignees.first.avatarUrl.isEmpty
                ? null
                : _assignees.first.avatarUrl,
            size: 16,
          ),
    label: _assignees.isEmpty
        ? 'Assignees'
        : _assignees.map((a) => a.login).join(', '),
    entries: () => [
      if (_assignable == null)
        const MenuItem('Loading…', onSelect: null)
      else
        for (final person in _assignable!)
          MenuItem(
            person.login,
            checked: _assignees.any((a) => a.id == person.id),
            onSelect: () => setState(() {
              _assignees = _assignees.any((a) => a.id == person.id)
                  ? _assignees.where((a) => a.id != person.id).toList()
                  : [..._assignees, person];
            }),
          ),
    ],
  );
}

/// Reading order, but one Tab stop a field: a text field also has a
/// focusable wrapper around it, which is passed over.
class _FieldStops extends ReadingOrderTraversalPolicy {
  static bool _field(FocusNode node) =>
      node.context?.findAncestorStateOfType<EditableTextState>() != null;

  @override
  Iterable<FocusNode> sortDescendants(
    Iterable<FocusNode> descendants,
    FocusNode currentNode,
  ) => super.sortDescendants([
    for (final node in descendants)
      if (node == currentNode || _field(node) || !node.descendants.any(_field))
        node,
  ], currentNode);
}

/// A choice as a small tag: what is chosen, opening its menu; with a button
/// to clear it when `onClear` is given.
class _Chip extends StatefulWidget {
  const _Chip({
    super.key,
    required this.leading,
    required this.label,
    required this.entries,
    this.onClear,
  });

  final Widget leading;
  final String label;
  final List<MenuEntry> Function() entries;
  final VoidCallback? onClear;

  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  final _menu = MenuController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Menu(
    controller: _menu,
    entries: widget.entries,
    // Tab goes on from the chip its menu was opened from.
    onOpenChanged: (open) {
      if (!open && mounted) _focus.requestFocus();
    },
    child: PressableBox(
      focusNode: _focus,
      mouseCursor: buttonCursor,
      onPress: _menu.open,
      style: BoxStyler()
          .height(32)
          .padding(.horizontal(TwSpacing.s2_5()))
          .borderRadius(.all(TwRadius.lg()))
          .border(.all(.color(GD.border())))
          .onHovered(.color(GD.secondary()))
          .onFocused(.border(.all(.color(GD.ring())))),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          widget.leading,
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Label(
              widget.label,
              size: TwText.sm,
              weight: medium,
              color: GD.mutedForeground,
              maxLines: 1,
            ),
          ),
          if (widget.onClear case final clear?)
            PressableBox(
              key: const ValueKey('chip-clear'),
              mouseCursor: buttonCursor,
              onPress: clear,
              style: BoxStyler()
                  .borderRadius(.all(TwRadius.md()))
                  .onFocused(.color(GD.secondaryHover())),
              child: const GitIcon(
                Icons.dismiss,
                size: 16,
                color: GD.mutedForeground,
              ),
            ),
        ],
      ),
    ),
  );
}
