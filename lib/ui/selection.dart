/// Tasks picked with Command-click: board cards (issues) and the issue
/// modal's sub-issue rows, each a selection of its own. Shift-click picks
/// every task from the last one picked to the clicked one, in the order
/// they are shown. They drag together and their menu acts on them all. A
/// plain press, or Escape, clears them.
library;

import 'package:signals/signals_flutter.dart';

import '../state/issues.dart';

final selection = Selection._();

class Selection {
  Selection._();

  /// Picked board cards, in the order they were picked.
  final issues = signal<List<IssueId>>(const []);

  /// Picked sub-issue rows (their ids), in the order they were picked.
  final subs = signal<List<String>>(const []);

  /// The card a Shift-click's range starts from: the last one
  /// Command-clicked or Shift-clicked.
  IssueId? _anchorIssue;

  /// As `_anchorIssue`, for sub-issue rows.
  String? _anchorSub;

  /// Clears both selections.
  void clear() {
    batch(() {
      if (issues.peek().isNotEmpty) issues.value = const [];
      if (subs.peek().isNotEmpty) subs.value = const [];
    });
    _anchorIssue = null;
    _anchorSub = null;
  }

  /// Picks `id`, or unpicks it if picked (Command-click on a card).
  void toggleIssue(IssueId id) {
    batch(() {
      subs.value = const [];
      issues.value = _toggle(issues.peek(), id);
    });
    _anchorSub = null;
    _anchorIssue = id;
  }

  /// A Shift-click on the card `id`: picks the cards from the anchor to it
  /// in `shown` (the cards in the order the view shows them), keeping those
  /// already picked. With no anchor it picks `id` alone.
  void extendIssues(IssueId id, List<IssueId> shown) {
    final anchor = _anchorIssue;
    if (anchor == null) return toggleIssue(id);
    batch(() {
      subs.value = const [];
      issues.value = _addAll(issues.peek(), _between(shown, anchor, id));
    });
    _anchorSub = null;
    _anchorIssue = id;
  }

  /// Picks the sub-issue `id`, or unpicks it (Command-click on a row).
  void toggleSub(String id) {
    batch(() {
      issues.value = const [];
      subs.value = _toggle(subs.peek(), id);
    });
    _anchorIssue = null;
    _anchorSub = id;
  }

  /// As [extendIssues], for the sub-issue rows (`shown`: their ids in the
  /// list's order).
  void extendSubs(String id, List<String> shown) {
    final anchor = _anchorSub;
    if (anchor == null) return toggleSub(id);
    batch(() {
      issues.value = const [];
      subs.value = _addAll(subs.peek(), _between(shown, anchor, id));
    });
    _anchorIssue = null;
    _anchorSub = id;
  }

  /// Whether the card `id` is picked (tracked).
  bool hasIssue(IssueId id) => issues.value.contains(id);

  /// Whether the sub-issue `id` is picked (tracked).
  bool hasSub(String id) => subs.value.contains(id);

  /// What a drag or menu of the card `id` acts on: the picked cards if `id`
  /// is one of several, else `id` alone.
  List<IssueId> issueGroup(IssueId id) {
    final picked = issues.peek();
    return picked.length > 1 && picked.contains(id) ? picked : [id];
  }

  /// As [issueGroup], for the sub-issue `id`.
  List<String> subGroup(String id) {
    final picked = subs.peek();
    return picked.length > 1 && picked.contains(id) ? picked : [id];
  }
}

/// The items of `shown` from `a` to `b` (either way round), both included;
/// just `b` if `a` is not shown.
List<T> _between<T>(List<T> shown, T a, T b) {
  final x = shown.indexOf(a), y = shown.indexOf(b);
  if (x < 0 || y < 0) return [b];
  return shown.sublist(x < y ? x : y, (x < y ? y : x) + 1);
}

/// `list` with the `items` not in it yet added, in order.
List<T> _addAll<T>(List<T> list, List<T> items) => [
  ...list,
  for (final item in items)
    if (!list.contains(item)) item,
];

List<T> _toggle<T>(List<T> list, T item) => list.contains(item)
    ? (list.where((i) => i != item).toList())
    : [...list, item];
