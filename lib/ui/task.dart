/// Figma "Task": an issue, as a board card or a list row, with its status
/// circle (pressed, a sub-issue's marks it Done or Todo; a board's
/// issues change Status from their menu or the issue modal), its title
/// and, on hover, a "more" button that opens its menu (as
/// a right click does). Pressed anywhere else, title included, it opens in
/// the issue modal, where it is edited. Command-pressed, it is picked
/// ([selection]); Shift-pressed, so is every Task from the last one picked
/// to it. Picked Tasks show it, drag together and share their menu.
/// Command-C copies their links, or the link of the Task under the pointer.
///
/// The Inbox's drafts are list rows whose circle completes them (Done ones
/// don't show there: a draft is open or done); their menu, and dragging them onto a sidebar board,
/// move them to a board as issues.
///
/// A board's issues ([IssueTask]) and the issue modal's sub-issues
/// ([SubIssueTask]) are Tasks; a [TaskModel] says what one shows and what
/// its circle, menu and drag do.
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../github/details.dart' show SubIssue, openFirst;
import '../github/native.dart';
import '../state/issue_view.dart';
import '../state/issues.dart';
import '../state/repositories.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'confirm_modal.dart';
import 'drag.dart';
import 'icon.dart';
import 'menu.dart';
import '../state/user.dart';
import 'selection.dart';

/// Figma's `type` variant.
enum TaskType { board, list }

/// Several picked Tasks, for their shared menu.
class Group {
  const Group({
    required this.count,
    required this.allDone,
    required this.setDone,
    required this.urls,
    this.allAssigned = false,
    this.assign,
    required this.delete,
    this.moveTo = const [],
  });

  final int count;

  /// All of them are Done: the menu reopens them, else completes them.
  final bool allDone;

  /// Completes them (true), or reopens them.
  final ValueChanged<bool> setDone;

  /// All of them are assigned to the user: the menu unassigns them, else
  /// assigns them.
  final bool allAssigned;

  /// Assigns them to the user, or unassigns; null where that isn't offered.
  final ValueChanged<bool>? assign;

  /// Their web pages (those that have one).
  final List<String> urls;

  /// Deletes them all.
  final VoidCallback delete;

  /// The boards they move to (Inbox drafts), each with what moves them.
  final List<MoveTarget> moveTo;
}

/// A board a task moves to from its menu: its name and what moves it.
typedef MoveTarget = (String, VoidCallback);

/// What a Task shows and does.
class TaskModel {
  const TaskModel({
    required this.title,
    required this.status,
    required this.url,
    required this.open,
    this.toggle,
    required this.selected,
    required this.pick,
    required this.extend,
    required this.group,
    required this.delete,
    this.moveTo,
    this.assignedToMe = false,
    this.assign,
  });

  final String title;
  final StatusKind status;

  /// Its web page, asked for when its menu opens (a new issue has one once
  /// GitHub has made it).
  final String? Function() url;
  final VoidCallback open;

  /// Its circle: Done, or a Done one Todo. Null: the circle doesn't press
  /// (a board's issues: only sub-issues complete with a press).
  final VoidCallback? toggle;

  /// Whether it is picked (tracked).
  final bool Function() selected;

  /// A Command-press: picks it, or unpicks it.
  final VoidCallback pick;

  /// A Shift-press: picks the Tasks from the last one picked to it.
  final VoidCallback extend;

  /// The Tasks picked with it, when it is one of several: what its menu
  /// acts on.
  final Group? Function() group;
  final VoidCallback delete;

  /// The boards it moves to (an Inbox draft), asked for when its menu
  /// opens; null for others.
  final List<MoveTarget> Function()? moveTo;

  /// Whether the user is assigned, and what assigns or unassigns them; null
  /// where that isn't offered (issues GitHub is still making).
  final bool assignedToMe;
  final ValueChanged<bool>? assign;
}

/// A board's issue, as a card (dragged to another column) or a list row.
class IssueTask extends StatelessWidget {
  const IssueTask(this.issue, this.type, {super.key});

  final Issue issue;
  final TaskType type;

  bool get _inInbox => issue.repo == RepoId.inbox;

  /// The boards Inbox drafts `ids` move to: every added one, in the
  /// sidebar's order.
  static List<MoveTarget> _moveTargets(List<IssueId> ids) => [
    for (final board in repositories.list.peek())
      if (board.projectId != null)
        (
          board.title,
          () {
            selection.clear();
            issues.moveToBoard(ids, board.id);
          },
        ),
  ];

  TaskModel _model() {
    final Issue(:id, :repo) = issue;
    bool done(Issue i) => StatusKind.of(i.status) == StatusKind.done;
    return TaskModel(
      title: issue.title,
      status: StatusKind.of(issue.status),
      url: () => issues.find(id)?.url,
      open: () => issueView.show(id),
      // An Inbox draft completes with a press (and leaves the Inbox).
      toggle: _inInbox ? () => issues.toggleDone(id) : null,
      moveTo: _inInbox && !issue.isPending ? () => _moveTargets([id]) : null,
      delete: () => issues.delete(id),
      assignedToMe: issue.assignedToMe,
      assign: issue.isPending
          ? null
          : (assigned) => issues.assignToMe([id], assigned),
      selected: () => selection.hasIssue(id),
      pick: () => selection.toggleIssue(id),
      extend: () => selection.extendIssues(id, _shownOrder(repo, type)),
      group: () {
        final ids = selection.issueGroup(id);
        if (ids.length < 2) return null;
        final picked = [for (final i in ids) ?issues.find(i)];
        return Group(
          count: picked.length,
          allDone: picked.every(done),
          setDone: (target) => issues.together(() {
            for (final i in [for (final i in ids) ?issues.find(i)]) {
              if (done(i) != target) issues.toggleDone(i.id);
            }
          }),
          allAssigned: picked.every((i) => i.assignedToMe),
          assign: (assigned) => issues.assignToMe(ids, assigned),
          urls: [for (final i in picked) ?i.url],
          delete: () {
            for (final i in ids) {
              issues.delete(i);
            }
          },
          moveTo: _inInbox
              ? _moveTargets([
                  for (final i in picked)
                    if (!i.isPending) i.id,
                ])
              : const [],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = _model();
    if (type == TaskType.list) {
      if (_inInbox && !issue.isPending) return _inboxRow(model);
      return _assignedRow(model);
    }
    final Issue(:id, :repo) = issue;
    return DragRegistration(
      register: (owner, key) => boardDrag.registerCard(owner, repo, id, key),
      unregister: boardDrag.unregister,
      child: LayoutBuilder(
        builder: (context, constraints) => Draggable<IssueId>(
          data: id,
          dragAnchorStrategy: childDragAnchorStrategy,
          onDragStarted: () {
            boardDrag.start(repo, id);
            linkDrag.startIssues(boardDrag.group(repo, id));
          },
          onDragUpdate: (details) => boardDrag.update(details.globalPosition),
          onDragEnd: (details) {
            boardDrag.end(_pointer);
            linkDrag.end();
          },
          feedback: SignalBuilder(
            builder: (context) => TaskGhost(
              title: issue.title,
              status: StatusKind.of(issue.status),
              type: TaskType.board,
              width: constraints.maxWidth,
              count: boardDrag.group(repo, id).length,
            ),
          ),
          child: Listener(
            onPointerMove: (event) => _pointer = event.position,
            child: SignalBuilder(
              builder: (context) {
                // Its copy moves; it stays, faded, where it was (as do the
                // cards picked with it).
                final dragged = boardDrag.dragging.value;
                final faded =
                    dragged != null &&
                    (dragged == id ||
                        (selection.hasIssue(dragged) &&
                            selection.hasIssue(id)));
                return Opacity(
                  opacity: faded ? 0.4 : 1,
                  child: TaskRow(model: model, type: TaskType.board),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

extension on IssueTask {
  /// An Assigned row, which drags only into the terminal.
  Widget _assignedRow(TaskModel model) {
    final id = issue.id;
    return LayoutBuilder(
      builder: (context, constraints) => Draggable<IssueId>(
        data: id,
        dragAnchorStrategy: childDragAnchorStrategy,
        onDragStarted: () => linkDrag.startIssues(selection.issueGroup(id)),
        onDragEnd: (_) => linkDrag.end(),
        feedback: TaskGhost(
          title: issue.title,
          status: StatusKind.of(issue.status),
          type: TaskType.list,
          width: constraints.maxWidth,
          count: selection.issueGroup(id).length,
        ),
        child: TaskRow(model: model, type: TaskType.list),
      ),
    );
  }

  /// An Inbox draft's row, which drags onto a sidebar board.
  Widget _inboxRow(TaskModel model) {
    final id = issue.id;
    return LayoutBuilder(
      builder: (context, constraints) => Draggable<IssueId>(
        data: id,
        dragAnchorStrategy: childDragAnchorStrategy,
        onDragStarted: () {
          inboxDrag.start(id);
          linkDrag.startIssues(inboxDrag.group(id));
        },
        onDragUpdate: (details) => inboxDrag.update(details.globalPosition),
        onDragEnd: (_) {
          inboxDrag.end(_pointer);
          linkDrag.end();
        },
        feedback: TaskGhost(
          title: issue.title,
          status: StatusKind.of(issue.status),
          type: TaskType.list,
          width: constraints.maxWidth,
          count: inboxDrag.group(id).length,
        ),
        child: Listener(
          onPointerMove: (event) => _pointer = event.position,
          child: SignalBuilder(
            builder: (context) {
              final dragged = inboxDrag.dragging.value;
              final faded =
                  dragged != null &&
                  (dragged == id ||
                      (selection.hasIssue(dragged) && selection.hasIssue(id)));
              return Opacity(
                opacity: faded ? 0.4 : 1,
                child: TaskRow(model: model, type: TaskType.list),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Where the pointer last was over a dragged task (a drag's end has only
/// its copy's position).
Offset _pointer = Offset.zero;

/// A sub-issue of the issue the modal shows, as a list row: its circle
/// closes or reopens it, it opens in the modal, and it drags up or down the
/// list to reorder it.
class SubIssueTask extends StatelessWidget {
  const SubIssueTask(this.sub, {super.key});

  final SubIssue sub;

  List<SubIssue> _subs() => switch (issueView.details.peek()) {
    Ready(:final details) => details.subIssues,
    _ => const [],
  };

  TaskModel _model() {
    final id = sub.id;
    return TaskModel(
      title: sub.title,
      status: sub.closed ? StatusKind.done : StatusKind.todo,
      url: () => sub.url,
      open: () => issueView.showSubIssue(sub),
      toggle: () => issueView.toggleSubIssue(id),
      delete: () => issueView.deleteSubIssue(id),
      assignedToMe: sub.assignees.contains(userState.login),
      assign: (assigned) => issueView.assignSubIssues([id], assigned),
      selected: () => selection.hasSub(id),
      pick: () => selection.toggleSub(id),
      // As the section lists them: open, then Done.
      extend: () =>
          selection.extendSubs(id, [for (final s in openFirst(_subs())) s.id]),
      group: () {
        final ids = selection.subGroup(id);
        if (ids.length < 2) return null;
        final picked = _subs().where((s) => ids.contains(s.id)).toList();
        return Group(
          count: picked.length,
          allDone: picked.every((s) => s.closed),
          urls: [for (final s in picked) s.url],
          setDone: (target) {
            for (final s in picked.where((s) => s.closed != target)) {
              issueView.toggleSubIssue(s.id);
            }
          },
          allAssigned: picked.every(
            (s) => s.assignees.contains(userState.login),
          ),
          assign: (assigned) => issueView.assignSubIssues(ids, assigned),
          delete: () {
            for (final s in picked) {
              issueView.deleteSubIssue(s.id);
            }
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = _model();
    return DragRegistration(
      register: (owner, key) => rowReorder.register(owner, sub.id, key),
      unregister: rowReorder.unregister,
      child: LayoutBuilder(
        builder: (context, constraints) => Draggable<String>(
          data: sub.id,
          dragAnchorStrategy: childDragAnchorStrategy,
          onDragStarted: () => rowReorder.start(sub.id),
          onDragUpdate: (details) => rowReorder.update(details.globalPosition),
          onDragEnd: (_) {
            if (rowReorder.end(_pointer) case (final group, final after)) {
              issueView.moveSubIssues(group, after);
            }
          },
          feedback: TaskGhost(
            title: sub.title,
            status: model.status,
            type: TaskType.list,
            width: constraints.maxWidth,
            count: selection.subGroup(sub.id).length,
          ),
          child: Listener(
            onPointerMove: (event) => _pointer = event.position,
            child: SignalBuilder(
              builder: (context) {
                final dragged = rowReorder.dragging.value;
                final faded =
                    dragged != null &&
                    (dragged == sub.id ||
                        (selection.hasSub(dragged) &&
                            selection.hasSub(sub.id)));
                return Opacity(
                  opacity: faded ? 0.4 : 1,
                  child: TaskRow(model: model, type: TaskType.list),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// The cards in the order the view of `type` shows them, for a
/// Shift-click's range: a board (`repo`'s) column by column, left to right,
/// each top to bottom; the Inbox top to bottom; the Assigned list
/// repository by repository.
List<IssueId> _shownOrder(RepoId repo, TaskType type) {
  final groups = untracked(
    () => switch (type) {
      TaskType.board => issues.board(repo),
      TaskType.list when repo == RepoId.inbox => [('', issues.inbox())],
      TaskType.list => issues.assigned(),
    },
  );
  return [
    for (final (_, list) in groups)
      for (final i in list) i.id,
  ];
}

/// A Task: the circle, title and menu, in the card or row look.
class TaskRow extends SignalStatefulWidget {
  const TaskRow({super.key, required this.model, required this.type});

  final TaskModel model;
  final TaskType type;

  @override
  State<TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<TaskRow> {
  final _menu = MenuController();
  bool _hovered = false;
  bool _menuOpen = false;

  TaskModel get model => widget.model;

  void _hover(bool hovered) {
    setState(() => _hovered = hovered);
    if (hovered) {
      _underPointer = this;
    } else if (_underPointer == this) {
      _underPointer = null;
    }
  }

  @override
  void dispose() {
    if (_underPointer == this) _underPointer = null;
    super.dispose();
  }

  void _press() {
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isShiftPressed) {
      model.extend();
    } else if (keyboard.isMetaPressed) {
      model.pick();
    } else {
      selection.clear();
      model.open();
    }
  }

  BoxStyler _look(bool selected) => switch (widget.type) {
    // Figma's `type=board`. Picked, its border is gray and it keeps
    // its hover background.
    TaskType.board =>
      BoxStyler()
          .padding(.all(TwSpacing.s3()))
          .borderRadius(.all(TwRadius.lg()))
          .border(.all(.color(selected ? GD.inputFocus() : GD.border())))
          .color(selected ? GD.cardHover() : GD.card())
          .onHovered(.color(GD.cardHover())),
    // Figma's `type=list`. Picked, it keeps its hover background.
    TaskType.list =>
      BoxStyler()
          .padding(
            .symmetric(horizontal: TwSpacing.s3(), vertical: TwSpacing.s2()),
          )
          .constraints(.minHeight(56))
          .border(.bottom(.color(GD.border())))
          .color(selected ? GD.rowHover() : const Color(0x00000000))
          .onHovered(.color(GD.rowHover())),
  };

  @override
  Widget build(BuildContext context) {
    final selected = model.selected();
    return MouseRegion(
      onEnter: (_) => _hover(true),
      onExit: (_) => _hover(false),
      child: GestureDetector(
        // A right click opens its menu too.
        onSecondaryTapUp: (press) => _menu.open(position: press.globalPosition),
        child: PressableBox(
          mouseCursor: buttonCursor,
          onPress: _press,
          style: _look(selected).alignment(.centerLeft),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    StatusCircle(model.status, onPress: model.toggle),
                    Expanded(
                      child: Label(model.title, maxLines: 3, height: 24),
                    ),
                  ],
                ),
              ),
              Menu(
                controller: _menu,
                alignEnd: true,
                entries: _entries,
                onOpenChanged: (open) => setState(() => _menuOpen = open),
                child: Opacity(
                  opacity: _hovered || _menuOpen ? 1 : 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (press) =>
                        _menu.open(position: press.globalPosition),
                    child: const GitIcon(Icons.more),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One of several picked: the same menu, acting on them all, with Complete
  /// or Reopen added.
  List<MenuEntry> _entries() {
    final group = model.group();
    final url = model.url();
    final urls = group?.urls ?? [?url];
    final assign = group == null ? model.assign : group.assign;
    final assigned = group?.allAssigned ?? model.assignedToMe;
    return [
      // A new issue or draft has no page until GitHub has made it.
      if (urls.isNotEmpty)
        MenuItem(
          'Copy link',
          icon: Icons.link,
          onSelect: () => copyLinks(urls),
        ),
      if (group != null)
        MenuItem(
          group.allDone ? 'Reopen' : 'Complete',
          icon: group.allDone ? Icons.reopen : Icons.complete,
          onSelect: () => group.setDone(!group.allDone),
        ),
      if (urls.isNotEmpty)
        MenuItem(
          'Open on GitHub',
          icon: Icons.github,
          onSelect: () => urls.forEach(openUrl),
        ),
      if (assign != null)
        MenuItem(
          assigned ? 'Unassign me' : 'Assign to me',
          icon: Icons.personAdd,
          onSelect: () => assign(!assigned),
        ),
      ..._moveEntries(group?.moveTo ?? model.moveTo?.call() ?? const []),
      const MenuSeparator(),
      MenuItem(
        'Delete',
        icon: Icons.delete,
        destructive: true,
        onSelect: () => confirm(
          title: group == null
              ? 'Delete “${model.title}”?'
              : 'Delete ${group.count} tasks?',
          onConfirm: () {
            if (group == null) return model.delete();
            // They are gone: nothing stays picked.
            selection.clear();
            group.delete();
          },
        ),
      ),
    ];
  }
}

/// "Move to" and the boards a task moves to, if there are any.
List<MenuEntry> _moveEntries(List<MoveTarget> targets) => [
  if (targets.isNotEmpty) ...[
    const MenuSeparator(),
    const MenuTitle('Move to'),
    for (final (name, move) in targets)
      MenuItem(name, icon: Icons.book, onSelect: move),
  ],
];

/// The Task under the pointer, if any.
_TaskRowState? _underPointer;

/// Puts `urls` on the clipboard, one a line.
void copyLinks(List<String> urls) {
  if (urls.isEmpty) return;
  Clipboard.setData(ClipboardData(text: urls.join('\n')));
}

/// Command-C on tasks: copies the links of the picked Tasks (board cards
/// or sub-issues), else of the Task under the pointer. Whether there were
/// any to copy.
bool copyTaskLinks() {
  final picked = selection.issues.peek();
  final subs = selection.subs.peek();
  final List<String> urls;
  if (picked.isNotEmpty) {
    urls = [for (final id in picked) ?issues.find(id)?.url];
  } else if (subs.isNotEmpty) {
    final all = switch (issueView.details.peek()) {
      Ready(:final details) => details.subIssues,
      _ => const <SubIssue>[],
    };
    urls = [
      for (final id in subs) ?all.where((s) => s.id == id).firstOrNull?.url,
    ];
  } else if (_underPointer?.model.url() case final url?) {
    urls = [url];
  } else {
    return false;
  }
  copyLinks(urls);
  return urls.isNotEmpty;
}

/// A Task as it looks, with nothing to press: what follows the pointer
/// while it is dragged, lifted with a shadow, with a count badge when it
/// carries several.
class TaskGhost extends StatelessWidget {
  const TaskGhost({
    super.key,
    required this.title,
    required this.status,
    required this.type,
    required this.width,
    required this.count,
  });

  final String title;
  final StatusKind status;
  final TaskType type;
  final double width;
  final int count;

  @override
  Widget build(BuildContext context) {
    final look = switch (type) {
      TaskType.board =>
        BoxStyler()
            .padding(.all(TwSpacing.s3()))
            .borderRadius(.all(TwRadius.lg())),
      TaskType.list =>
        BoxStyler()
            .padding(
              .symmetric(horizontal: TwSpacing.s3(), vertical: TwSpacing.s2()),
            )
            .constraints(.minHeight(56))
            .borderRadius(.all(TwRadius.md())),
    };
    return SizedBox(
      width: width,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Box(
            style: look
                .border(.all(.color(GD.border())))
                .color(GD.card())
                .decoration(shadowLg)
                .alignment(.centerLeft),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                StatusCircle(status),
                Expanded(child: Label(title, maxLines: 3, height: 24)),
                // The "more" button's room, so the title wraps as on the
                // card.
                const SizedBox(width: 24, height: 24),
              ],
            ),
          ),
          if (count > 1)
            Positioned(
              top: -8,
              right: -8,
              child: Box(
                style: BoxStyler()
                    .constraints(.minWidth(24))
                    .height(24)
                    .padding(.horizontal(TwSpacing.s1_5()))
                    .borderRadius(.all(TwRadius.full()))
                    .color(GD.primary())
                    .alignment(.center),
                child: Label(
                  '$count',
                  size: TwText.xs,
                  weight: semibold,
                  color: GD.primaryForeground,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The status circle (Figma's "dot" icon: a 24pt ring, 2pt thick, filled
/// with its color at 10%), green for Todo, orange for In Progress, purple
/// for Done. Pressed, it runs `onPress` (the task's Done toggle).
class StatusCircle extends StatelessWidget {
  const StatusCircle(this.kind, {super.key, this.onPress, this.size = 24});

  final StatusKind kind;
  final VoidCallback? onPress;
  final double size;

  static ColorToken token(StatusKind kind) => switch (kind) {
    StatusKind.todo => GD.statusTodo,
    StatusKind.inProgress => GD.statusInProgress,
    StatusKind.done => GD.statusDone,
    StatusKind.other => GD.statusNone,
  };

  @override
  Widget build(BuildContext context) {
    final color = token(kind).resolve(context);
    final circle = Box(
      style: BoxStyler()
          .size(size, size)
          .borderRadius(.all(TwRadius.full()))
          .border(.all(.color(color).width(2)))
          .color(color.withValues(alpha: 0.1)),
    );
    if (onPress == null) return circle;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // Its own press: the task doesn't open.
      onTap: onPress,
      dragStartBehavior: DragStartBehavior.down,
      child: circle,
    );
  }
}
