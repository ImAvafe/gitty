/// Dragging tasks and sidebar rows (Flutter's [Draggable], measured with
/// global keys):
///
/// - a board card to another column or place ([BoardDrag]): its copy
///   follows the pointer, the card stays faded in its place, the column
///   under the pointer lights up and a green line shows where it lands;
/// - a sub-issue row up or down the issue modal's list ([RowReorder]);
/// - a sidebar repository row up or down its section ([SidebarDrag]);
/// - an Inbox draft onto a sidebar board, to move it there as an issue
///   ([InboxDrag]): the board's row under the pointer lights up.
///
/// A task picked with others ([selection]) drags them all: they land
/// together, in their shown order. Columns, cards and rows are measured
/// once when a drag starts: nothing under it moves meanwhile.
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:signals/signals_flutter.dart';

import '../state/issues.dart';
import '../state/repositories.dart';
import 'selection.dart';

/// The top-left and size of what `key` shows, in the window's points.
Rect? _measure(GlobalKey key) {
  final box = key.currentContext?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

final linkDrag = LinkDrag._();

/// What a drag would paste into the terminal: the dragged tasks' or doc's
/// GitHub links, while one is under way.
class LinkDrag {
  LinkDrag._();

  List<String>? urls;

  /// The terminal pane, where they drop.
  final target = GlobalKey();

  void start(Iterable<String> links) =>
      urls = links.isEmpty ? null : links.toList();

  void startIssues(Iterable<IssueId> ids) =>
      start([for (final id in ids) ?issues.find(id)?.url]);

  void end() => urls = null;

  /// Whether `pointer` is over the terminal.
  bool covers(Offset pointer) => _measure(target)?.contains(pointer) ?? false;
}

final boardDrag = BoardDrag._();

/// A board card being dragged.
class BoardDrag {
  BoardDrag._();

  /// The issue being dragged, if one is: the columns show they take drops.
  final dragging = signal<IssueId?>(null);

  /// The column under the pointer while a card is dragged: its status.
  final over = signal<String?>(null);

  /// Where the dragged card would land: its column and the card it would
  /// follow (null: the top). Null where a drop leaves it in place.
  final slot = signal<(String, IssueId?)?>(null);

  final _columns = <Object, (RepoId, String, GlobalKey)>{};
  final _cards = <Object, (RepoId, IssueId, GlobalKey)>{};

  /// Registers a column (`status` of `repo`'s board) under `owner` until
  /// [unregister].
  void registerColumn(
    Object owner,
    RepoId repo,
    String status,
    GlobalKey key,
  ) => _columns[owner] = (repo, status, key);

  void registerCard(Object owner, RepoId repo, IssueId issue, GlobalKey key) =>
      _cards[owner] = (repo, issue, key);

  void unregister(Object owner) {
    _columns.remove(owner);
    _cards.remove(owner);
  }

  // Measured when the drag starts.
  RepoId? _repo;
  List<IssueId> _group = const [];
  List<(String, double, double)> _spans = const [];
  Map<String, List<(IssueId, double)>> _tops = const {};

  /// What dragging `issue` moves: the cards picked with it on `repo`'s
  /// board, in the board's order, or `issue` alone.
  List<IssueId> group(RepoId repo, IssueId issue) {
    final picked = selection.issueGroup(issue);
    return [
      for (final i in issues.list.peek())
        if (i.repo == repo && picked.contains(i.id)) i.id,
    ];
  }

  void start(RepoId repo, IssueId issue) {
    _repo = repo;
    _group = group(repo, issue);
    _spans = [
      for (final (r, status, key) in _columns.values)
        if (r == repo)
          if (_measure(key) case final rect?) (status, rect.left, rect.right),
    ];
    _tops = {
      for (final (status, _, _) in _spans) status: _cardTops(repo, status),
    };
    dragging.value = issue;
  }

  void update(Offset pointer) {
    final issue = dragging.peek();
    if (issue == null) return;
    // Over the terminal under a column, the drop is its link, not a move.
    final column = linkDrag.covers(pointer) ? null : _nearestColumn(pointer.dx);
    (String, IssueId?)? landing;
    if (column != null) {
      final after = _slotAfter<IssueId>(_tops[column] ?? const [], pointer.dy);
      if (_group.length > 1 || !_stays(issue, column, after)) {
        landing = (column, after);
      }
    }
    batch(() {
      if (over.peek() != column) over.value = column;
      if (slot.peek() != landing) slot.value = landing;
    });
  }

  void end(Offset pointer) {
    final repo = _repo;
    final column = linkDrag.covers(pointer) ? null : _nearestColumn(pointer.dx);
    IssueId? before;
    if (column != null) {
      final tops = _tops[column] ?? const [];
      before = _cardFollowing(tops, _slotAfter(tops, pointer.dy));
    }
    final group = _group;
    batch(() {
      over.value = null;
      slot.value = null;
      dragging.value = null;
    });
    if (repo != null && column != null) {
      issues.moveIssues(group, column, before);
    }
  }

  /// The cards of `repo`'s column `status` on screen but the dragged ones,
  /// in the column's order, with their tops.
  List<(IssueId, double)> _cardTops(RepoId repo, String status) {
    final keys = {
      for (final (r, id, key) in _cards.values)
        if (r == repo) id: key,
    };
    return [
      for (final i in issues.list.peek())
        if (i.repo == repo && i.status == status && !_group.contains(i.id))
          if (keys[i.id] case final key?)
            if (_measure(key) case final rect?) (i.id, rect.top),
    ];
  }

  /// The column whose span holds `x`, else the nearest one within 48pt
  /// (let go far from every column: none).
  String? _nearestColumn(double x) {
    (double, String)? nearest;
    for (final (status, left, right) in _spans) {
      final distance = x < left
          ? left - x
          : x > right
          ? x - right
          : 0.0;
      if (nearest == null || distance < nearest.$1) {
        nearest = (distance, status);
      }
    }
    return nearest != null && nearest.$1 < 48 ? nearest.$2 : null;
  }

  /// Whether dropping `dragged` after `after` in `status` leaves it where
  /// it is (its own column, after the card it already follows).
  bool _stays(IssueId dragged, String status, IssueId? after) {
    final card = issues.find(dragged);
    if (card == null) return true;
    if (card.status != status) return false;
    final column = [
      for (final i in issues.list.peek())
        if (i.repo == card.repo && i.status == status) i.id,
    ];
    final at = column.indexOf(dragged);
    final previous = at > 0 ? column[at - 1] : null;
    return previous == after;
  }
}

/// The card a drop at `y` goes after: the hovered one (the last whose top
/// is above `y`); null above the first card, for the column's top.
T? _slotAfter<T>(List<(T, double)> tops, double y) {
  (T, double)? best;
  for (final top in tops) {
    if (top.$2 <= y && (best == null || top.$2 > best.$2)) best = top;
  }
  return best?.$1;
}

/// The card that follows `after` (null: the first card) in `tops`: what
/// [Issues.moveIssues] puts the dropped card before.
IssueId? _cardFollowing(List<(IssueId, double)> tops, IssueId? after) {
  if (after == null) return tops.firstOrNull?.$1;
  final at = tops.indexWhere((t) => t.$1 == after);
  return at >= 0 && at + 1 < tops.length ? tops[at + 1].$1 : null;
}

/// Where `dragged` (carrying `group`), let go at `y`, lands among `tops`
/// (rows, top to bottom): after the hovered row (the last other one whose
/// top is above `y`), or `(null,)` above them all, for the top. Null if it
/// would stay where it is.
(T?,)? _landing<T>(List<(T, double)> tops, T dragged, List<T> group, double y) {
  T? after;
  for (final (id, top) in tops) {
    if (!group.contains(id) && id != dragged && top <= y) after = id;
  }
  if (group.length > 1) return (after,);
  final at = tops.indexWhere((t) => t.$1 == dragged);
  if (at < 0) return null;
  final previous = at > 0 ? tops[at - 1].$1 : null;
  return after != previous ? (after,) : null;
}

final rowReorder = RowReorder._();

/// A row of the issue modal's sub-issue list being dragged up or down.
class RowReorder {
  RowReorder._();

  final dragging = signal<String?>(null);

  /// Where it would land: after that row (`(null,)`: the top). Null where a
  /// drop leaves it in place.
  final slot = signal<(String?,)?>(null);

  final _rows = <Object, (String, GlobalKey)>{};

  void register(Object owner, String id, GlobalKey key) =>
      _rows[owner] = (id, key);

  void unregister(Object owner) => _rows.remove(owner);

  List<(String, double)> _tops = const [];
  List<String> _group = const [];

  List<(String, double)> _rowTops() {
    final tops = [
      for (final (id, key) in _rows.values)
        if (_measure(key) case final rect?) (id, rect.top),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    return tops;
  }

  void start(String item) {
    _tops = _rowTops();
    final picked = selection.subGroup(item);
    _group = [
      for (final (id, _) in _tops)
        if (picked.contains(id)) id,
    ];
    dragging.value = item;
  }

  /// How many rows the drag carries.
  int get count => _group.length;

  void update(Offset pointer) {
    final item = dragging.peek();
    if (item == null) return;
    final landing = _landing(_tops, item, _group, pointer.dy);
    if (slot.peek() != landing) slot.value = landing;
  }

  /// Ends the drag: the rows moved and the row they now follow, if the
  /// drop moves them.
  (List<String>, String?)? end(Offset pointer) {
    final item = dragging.peek();
    batch(() {
      slot.value = null;
      dragging.value = null;
    });
    if (item == null) return null;
    final landing = _landing(_tops, item, _group, pointer.dy);
    return landing == null ? null : (_group, landing.$1);
  }
}

/// A sidebar section whose rows reorder.
enum Section { favorites, repositories }

final sidebarDrag = SidebarDrag._();

/// A sidebar repository row being dragged up or down its section.
class SidebarDrag {
  SidebarDrag._();

  final dragging = signal<(Section, RepoId)?>(null);

  /// Where it would land: after that row of its section (`(section, null)`:
  /// the top). Null where a drop leaves it in place.
  final slot = signal<(Section, RepoId?)?>(null);

  final _rows = <Object, (Section, RepoId, GlobalKey)>{};

  void register(Object owner, Section section, RepoId id, GlobalKey key) =>
      _rows[owner] = (section, id, key);

  void unregister(Object owner) => _rows.remove(owner);

  /// The rows on screen, measured now.
  List<(Section, RepoId, Rect)> _rects() => [
    for (final (section, repo, key) in _rows.values)
      if (_measure(key) case final rect?) (section, repo, rect),
  ];

  List<(RepoId, double)> _tops = const [];

  void start(Section section, RepoId id) {
    _tops = [
      for (final (s, repo, key) in _rows.values)
        if (s == section)
          if (_measure(key) case final rect?) (repo, rect.top),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    dragging.value = (section, id);
  }

  void update(Offset pointer) {
    final (section, id) = dragging.peek() ?? (null, null);
    if (section == null || id == null) return;
    final landing = _landing(_tops, id, [id], pointer.dy);
    final next = landing == null ? null : (section, landing.$1);
    if (slot.peek() != next) slot.value = next;
  }

  void end(Offset pointer) {
    final dragged = dragging.peek();
    batch(() {
      slot.value = null;
      dragging.value = null;
    });
    if (dragged == null) return;
    final (section, id) = dragged;
    final landing = _landing(_tops, id, [id], pointer.dy);
    if (landing == null) return;
    switch (section) {
      case Section.favorites:
        repositories.moveFavorite(id, landing.$1);
      case Section.repositories:
        repositories.moveRepository(id, landing.$1);
    }
  }
}

/// Registers a column, card or row with its drag for as long as it is
/// shown, measured through its own [GlobalKey].
class DragRegistration extends StatefulWidget {
  const DragRegistration({
    super.key,
    required this.register,
    required this.unregister,
    required this.child,
  });

  final void Function(Object owner, GlobalKey key) register;
  final void Function(Object owner) unregister;
  final Widget child;

  @override
  State<DragRegistration> createState() => _DragRegistrationState();
}

class _DragRegistrationState extends State<DragRegistration> {
  final _key = GlobalKey();

  @override
  Widget build(BuildContext context) {
    widget.register(this, _key);
    return KeyedSubtree(key: _key, child: widget.child);
  }

  @override
  void dispose() {
    widget.unregister(this);
    super.dispose();
  }
}

final inboxDrag = InboxDrag._();

/// An Inbox draft (and those picked with it) being dragged onto a sidebar
/// board.
class InboxDrag {
  InboxDrag._();

  /// The draft being dragged, if one is.
  final dragging = signal<IssueId?>(null);

  /// The sidebar row under the pointer: the board a drop moves it to.
  final target = signal<(Section, RepoId)?>(null);

  // Measured when the drag starts.
  List<IssueId> _group = const [];
  List<(Section, RepoId, Rect)> _rows = const [];

  /// What dragging `issue` moves: the drafts picked with it, in the
  /// Inbox's order, or `issue` alone.
  List<IssueId> group(IssueId issue) => boardDrag.group(RepoId.inbox, issue);

  void start(IssueId issue) {
    _group = group(issue);
    _rows = sidebarDrag._rects();
    dragging.value = issue;
  }

  (Section, RepoId)? _rowAt(Offset pointer) {
    for (final (section, repo, rect) in _rows) {
      if (rect.contains(pointer)) return (section, repo);
    }
    return null;
  }

  void update(Offset pointer) {
    if (dragging.peek() == null) return;
    final row = _rowAt(pointer);
    if (target.peek() != row) target.value = row;
  }

  void end(Offset pointer) {
    final row = _rowAt(pointer);
    final group = _group;
    batch(() {
      target.value = null;
      dragging.value = null;
    });
    if (row == null) return;
    // They leave the Inbox: nothing stays picked.
    selection.clear();
    issues.moveToBoard(group, row.$2);
  }
}

/// A [Draggable] that starts only once the pointer has gone as far as a
/// press may wobble. Flutter's own starts a mouse drag after one point, so
/// a click that moves a little becomes a drag and the press is lost.
class SlopDraggable<T extends Object> extends Draggable<T> {
  const SlopDraggable({
    super.key,
    required super.child,
    required super.feedback,
    super.data,
    super.dragAnchorStrategy,
    super.onDragStarted,
    super.onDragUpdate,
    super.onDragEnd,
  });

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) =>
      _SlopDragRecognizer(allowedButtonsFilter: allowedButtonsFilter)
        ..onStart = onStart;
}

class _SlopDragRecognizer extends MultiDragGestureRecognizer {
  _SlopDragRecognizer({super.allowedButtonsFilter}) : super(debugOwner: null);

  @override
  MultiDragPointerState createNewPointerState(PointerDownEvent event) =>
      _SlopPointerState(event.position, event.kind, gestureSettings);

  @override
  String get debugDescription => 'slop multidrag';
}

class _SlopPointerState extends MultiDragPointerState {
  _SlopPointerState(super.initialPosition, super.kind, super.gestureSettings);

  /// A tap gives up past the same distance ([kTouchSlop]), so a press is
  /// one or the other.
  @override
  void checkForResolutionAfterMove() {
    if (pendingDelta!.distance > (gestureSettings?.touchSlop ?? kTouchSlop)) {
      resolve(GestureDisposition.accepted);
    }
  }

  @override
  void accepted(GestureMultiDragStartCallback starter) =>
      starter(initialPosition);
}
