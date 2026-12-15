/// Figma "AddRepositoryModal": every repository the user can reach, to add
/// one to GitDash. The sidebar's Repositories "+" opens it. Typing filters
/// the list, the arrow keys move the highlight, Return or Add repository
/// adds the highlighted one (making its GitHub Project), and Escape, the
/// dismiss button, Cancel or a press beside it closes it. A name the user
/// has no repository by ends the list with a row to create it: a private
/// repository on their own account, added like the others.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../github/api.dart' show RepositoryRef, repositoryName;
import '../state/repositories.dart';
import '../state/user.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'icon.dart';
import 'modal.dart';

/// The list's height at most: about six rows.
const _listHeight = 288.0;

class AddRepositoryModal extends SignalStatefulWidget {
  const AddRepositoryModal({super.key});

  @override
  State<AddRepositoryModal> createState() => _AddRepositoryModalState();
}

class _AddRepositoryModalState extends State<AddRepositoryModal> {
  final _field = TextEditingController();
  final _query = signal('');

  /// The highlighted row, in [_matches].
  final _highlighted = signal(0);

  /// The repository the user chose to add (`owner/name`), until it is added
  /// or fails.
  final _requested = signal<String?>(null);

  late final EffectCleanup _closeWhenAdded;

  @override
  void initState() {
    super.initState();
    // Closes once the chosen repository is added (its board is shown).
    _closeWhenAdded = effect(() {
      final name = _requested.value;
      if (name != null && repositories.isAdded(name)) {
        untracked(repositories.hidePicker);
      }
    });
  }

  @override
  void dispose() {
    _closeWhenAdded();
    _field.dispose();
    super.dispose();
  }

  /// The repositories whose `owner/name` holds the query (any case), most
  /// recently pushed first.
  List<RepositoryRef> _matches() {
    final query = _query.value.trim().toLowerCase();
    return [
      for (final r in repositories.available.value ?? const <RepositoryRef>[])
        if (r.nameWithOwner.toLowerCase().contains(query)) r,
    ];
  }

  RepositoryRef? _highlightedRepo() =>
      _matches().elementAtOrNull(_highlighted.value);

  /// The repository the query would create (its name), when the user has
  /// none by that name.
  String? _newName() {
    final name = repositoryName(_query.value);
    if (name == null) return null;
    final full = '${userState.login}/$name'.toLowerCase();
    final taken = (repositories.available.value ?? const <RepositoryRef>[]).any(
      (r) => r.nameWithOwner.toLowerCase() == full,
    );
    return taken ? null : name;
  }

  /// The new repository's name, when its row (after the matches) is
  /// highlighted.
  String? _creating() =>
      _highlighted.value == _matches().length ? _newName() : null;

  void _moveHighlight(int by) {
    final count = untracked(
      () => _matches().length + (_newName() == null ? 0 : 1),
    );
    if (count == 0) return;
    _highlighted.value = (_highlighted.peek() + by).clamp(0, count - 1);
  }

  /// Adds the highlighted repository, if it is not added yet, or creates
  /// the new one.
  void _add() {
    if (untracked(_creating) case final name?) {
      if (repositories.adding.peek() != null) return;
      _requested.value = '${userState.user.peek()?.login ?? ''}/$name';
      repositories.create(name);
      return;
    }
    final repo = untracked(_highlightedRepo);
    if (repo == null) return;
    if (untracked(() => repositories.isAdded(repo.nameWithOwner)) ||
        repositories.adding.peek() != null) {
      return;
    }
    _requested.value = repo.nameWithOwner;
    repositories.add(repo);
  }

  @override
  Widget build(BuildContext context) => ModalFrame(
    onClose: repositories.hidePicker,
    width: 512,
    border: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_searchBar(), _list(), _footer()],
    ),
  );

  /// Figma "SearchBar", for repositories.
  Widget _searchBar() => Box(
    style: BoxStyler()
        .padding(
          .symmetric(horizontal: TwSpacing.s4(), vertical: TwSpacing.s3()),
        )
        .border(.bottom(.color(GD.input()))),
    child: Row(
      spacing: 8,
      children: [
        const GitIcon(Icons.search, color: GD.mutedForeground),
        Expanded(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
                return KeyEventResult.ignored;
              }
              switch (event.logicalKey) {
                case LogicalKeyboardKey.arrowDown:
                  _moveHighlight(1);
                case LogicalKeyboardKey.arrowUp:
                  _moveHighlight(-1);
                default:
                  return KeyEventResult.ignored;
              }
              return KeyEventResult.handled;
            },
            child: GitTextField(
              controller: _field,
              hint: 'Add a repository...',
              size: baseText,
              weight: medium,
              autofocus: true,
              onChanged: (query) => batch(() {
                _query.value = query;
                _highlighted.value = 0;
              }),
              onSubmitted: (_) => _add(),
              onEscape: repositories.hidePicker,
            ),
          ),
        ),
        IconButton(
          Icons.dismiss,
          padding: 0,
          hover: GD.secondary,
          color: GD.mutedForeground,
          onPress: repositories.hidePicker,
        ),
      ],
    ),
  );

  /// "Your repositories" over the matching rows, or why there are none.
  Widget _list() {
    final Widget body;
    final matches = _matches();
    final newName = _newName();
    if (repositories.available.value == null) {
      body = const _Note('Loading your repositories…');
    } else if (matches.isNotEmpty || newName != null) {
      final highlighted = _highlighted.value;
      body = ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: _listHeight),
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: matches.length + (newName == null ? 0 : 1),
          itemBuilder: (context, i) => i < matches.length
              ? _Row(
                  repo: matches[i],
                  highlighted: highlighted == i,
                  onPress: () => _highlighted.value = i,
                )
              : _CreateRow(
                  name: newName!,
                  highlighted: highlighted == i,
                  onPress: () => _highlighted.value = i,
                ),
        ),
      );
    } else {
      body = const _Note('No repositories match.');
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(
            height: 24,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Label(
                'Your repositories',
                size: TwText.sm,
                weight: medium,
                color: GD.mutedForeground,
              ),
            ),
          ),
          body,
        ],
      ),
    );
  }

  /// What adding the highlighted repository does (or why it failed), then
  /// Cancel and Add repository.
  Widget _footer() {
    final adding = repositories.adding.value;
    final failed = _requested.value != null && adding == null;
    final highlighted = _highlightedRepo();
    final creating = _creating();
    final added =
        highlighted != null && repositories.isAdded(highlighted.nameWithOwner);
    final name = highlighted?.nameWithOwner.split('/').last;
    final note = switch (repositories.error.value) {
      final error? when failed => error,
      _ when creating != null =>
        'Creates the private repository $creating on your GitHub account, '
            'and its Project “$creating - GitDash”.',
      _ when highlighted == null =>
        'Adding a repository creates its own Project on your GitHub account.',
      _ when added => '$name is already on GitDash.',
      _ =>
        'Adding $name creates the Project “$name - GitDash” on your GitHub '
            'account, with the repository’s open issues.',
    };
    final canAdd =
        adding == null && (creating != null || highlighted != null && !added);
    return Box(
      style: BoxStyler()
          .padding(
            .symmetric(horizontal: TwSpacing.s4(), vertical: TwSpacing.s3()),
          )
          .border(.top(.color(GD.input()))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Label(
            note,
            size: TwText.sm,
            weight: medium,
            color: GD.mutedForeground,
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: 8,
            children: [
              Button(
                'Cancel',
                variant: ButtonVariant.secondary,
                horizontal: 16,
                vertical: 8,
                onPress: repositories.hidePicker,
              ),
              Opacity(
                opacity: canAdd ? 1 : 0.5,
                child: Button(
                  switch ((adding, creating)) {
                    (_?, _) => 'Adding…',
                    (null, _?) => 'Create repository',
                    (null, null) => 'Add repository',
                  },
                  horizontal: 16,
                  vertical: 8,
                  onPress: _add,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Label(
      message,
      size: TwText.sm,
      weight: medium,
      color: GD.mutedForeground,
    ),
  );
}

/// A repository: the book, `owner/` (gray) and the name, then Added (with a
/// check), Adding… or, for a private one, a lock. Gray on hover and while
/// highlighted.
class _Row extends SignalWidget {
  const _Row({
    required this.repo,
    required this.highlighted,
    required this.onPress,
  });

  final RepositoryRef repo;
  final bool highlighted;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    final full = repo.nameWithOwner;
    final slash = full.indexOf('/');
    final owner = slash < 0 ? '' : full.substring(0, slash + 1);
    final name = full.substring(slash + 1);
    final Widget? status;
    if (repositories.isAdded(full)) {
      status = const Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          GitIcon(Icons.checkmark, size: 16, color: GD.success),
          Label(
            'Added',
            size: TwText.sm,
            weight: medium,
            color: GD.mutedForeground,
          ),
        ],
      );
    } else if (repositories.adding.value == full) {
      status = const Label(
        'Adding…',
        size: TwText.sm,
        weight: medium,
        color: GD.mutedForeground,
      );
    } else if (repo.isPrivate) {
      status = const GitIcon(Icons.lock, size: 16, color: GD.mutedForeground);
    } else {
      status = null;
    }
    return PressableBox(
      mouseCursor: buttonCursor,
      onPress: onPress,
      style: BoxStyler()
          .padding(
            .symmetric(horizontal: TwSpacing.s4(), vertical: TwSpacing.s2_5()),
          )
          .color(highlighted ? GD.secondary() : const Color(0x00000000))
          .onHovered(.color(GD.secondary())),
      child: Row(
        spacing: 8,
        children: [
          const GitIcon(Icons.book),
          Expanded(
            child: Row(
              children: [
                Label(
                  owner,
                  size: baseText,
                  weight: medium,
                  color: GD.mutedForeground,
                ),
                Flexible(
                  child: Label(
                    name,
                    size: baseText,
                    weight: medium,
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ),
          ?status,
        ],
      ),
    );
  }
}

/// The row that creates a repository: the add icon and
/// `Create owner/name`, gray on hover and while highlighted; "Creating…"
/// while GitHub makes it.
class _CreateRow extends SignalWidget {
  const _CreateRow({
    required this.name,
    required this.highlighted,
    required this.onPress,
  });

  final String name;
  final bool highlighted;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    final full = '${userState.login}/$name';
    return PressableBox(
      mouseCursor: buttonCursor,
      onPress: onPress,
      style: BoxStyler()
          .padding(
            .symmetric(horizontal: TwSpacing.s4(), vertical: TwSpacing.s2_5()),
          )
          .color(highlighted ? GD.secondary() : const Color(0x00000000))
          .onHovered(.color(GD.secondary())),
      child: Row(
        spacing: 8,
        children: [
          const GitIcon(Icons.add),
          Expanded(
            child: Label(
              'Create $full',
              size: baseText,
              weight: medium,
              maxLines: 1,
            ),
          ),
          if (repositories.adding.value == full)
            const Label(
              'Creating…',
              size: TwText.sm,
              weight: medium,
              color: GD.mutedForeground,
            )
          else
            const GitIcon(Icons.lock, size: 16, color: GD.mutedForeground),
        ],
      ),
    );
  }
}
