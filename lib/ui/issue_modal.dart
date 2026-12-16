/// Figma "IssueModal": an issue in full. Pressing a task card (or its
/// menu's Open) opens it. The main column has the title, the description
/// (Markdown), the sub-issues and the comments with a box to add one; the
/// details column its Status, assignees, repository and when it was opened.
/// Everything the user may change is edited in place. Escape, the dismiss
/// button or a press beside it closes it.
library;

import 'package:flutter/widgets.dart';
import 'package:code_forge/code_forge.dart' show CodeForgeController;
import 'package:remix/remix.dart';
import 'package:signals/signals_flutter.dart';

import '../github/api.dart' show ItemKind;
import '../github/details.dart';
import '../github/native.dart';
import '../state/issue_view.dart';
import '../state/issues.dart';
import '../state/repositories.dart';
import '../state/user.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'confirm_modal.dart';
import 'drag.dart';
import 'icon.dart';
import 'menu.dart';
import 'modal.dart';
import 'profile.dart' show Avatar;
import 'selection.dart';
import 'task.dart';
import 'markdown.dart';
import 'text_box.dart';

/// Tailwind's `max-w-3xl` (Figma's `container/3xl`).
const _width = 768.0;

/// The details column's width (`w-56`).
const _sideWidth = 224.0;

/// What the modal shows of the issue besides its details.
class Showing {
  const Showing({
    required this.title,
    required this.status,
    required this.kind,
    required this.repository,
    required this.card,
    required this.url,
    required this.itemKind,
    required this.pending,
  });

  final String title;

  /// Its Status's name (a column of its board), or Open and Closed.
  final String status;

  /// Its circle's color: its Status's, or open (Todo) and closed (Done).
  final StatusKind kind;

  /// `owner/name`.
  final String repository;

  /// It is on a board: its card.
  final IssueId? card;
  final String? url;
  final ItemKind itemKind;

  /// GitHub is still making it.
  final bool pending;
}

/// The issue as the board has it now (title, Status), or a loose one as the
/// modal has it: null once a card is gone from the board (deleted), which
/// closes the modal (tracked).
Showing? _showing(Shown shown) {
  switch (shown) {
    case CardShown(:final id):
      final issue = issues.list.value.where((i) => i.id == id).firstOrNull;
      if (issue == null) return null;
      return Showing(
        title: issue.title,
        status: issue.status,
        kind: StatusKind.of(issue.status),
        repository: repositories.find(issue.repo)?.nameWithOwner ?? '',
        card: id,
        url: issue.url,
        itemKind: issue.kind,
        pending: issue.isPending,
      );
    case Loose():
      return Showing(
        title: shown.title,
        status: shown.closed ? 'Closed' : 'Open',
        kind: shown.closed ? StatusKind.done : StatusKind.todo,
        repository: shown.repository.nameWithOwner,
        card: null,
        url: shown.url,
        itemKind: ItemKind.issue,
        pending: false,
      );
  }
}

/// Closing lets go of the sub-issues picked in it.
void _close() {
  selection.clear();
  issueView.close();
}

class IssueModal extends SignalStatefulWidget {
  const IssueModal({super.key});

  @override
  State<IssueModal> createState() => _IssueModalState();
}

class _IssueModalState extends State<IssueModal> {
  late final EffectCleanup _closeWhenGone;

  @override
  void initState() {
    super.initState();
    _closeWhenGone = effect(() {
      final open = issueView.open.value;
      if (open != null && _showing(open) == null) untracked(_close);
    });
  }

  @override
  void dispose() {
    _closeWhenGone();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final open = issueView.open.value;
    final shown = open == null ? null : _showing(open);
    if (shown == null) return const SizedBox.shrink();
    return ModalFrame(
      onClose: _close,
      width: _width,
      top: 48,
      bottom: 48,
      border: true,
      child: GestureDetector(
        // A press on nothing that takes presses lets go of the picked
        // sub-issues.
        onTap: selection.clear,
        behavior: HitTestBehavior.translucent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(shown),
            Flexible(
              child: switch (issueView.details.value) {
                Loading() => const _Note('Loading…', padded: true),
                LoadFailed(:final message) => _Note(message, padded: true),
                // As tall as the longer column, up to the window's room;
                // the line between them runs the whole height.
                Ready(:final details) => Stack(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            child: _Main(shown, details, key: ValueKey(open)),
                          ),
                        ),
                        Flexible(
                          flex: 0,
                          child: SingleChildScrollView(
                            child: _Side(shown, details),
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      top: 0,
                      bottom: 0,
                      right: _sideWidth,
                      child: RemixDivider(
                        style: RemixDividerStyle()
                            .constraints(.width(1))
                            .color(GD.border()),
                      ),
                    ),
                  ],
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// The repository and number, then Open on GitHub, more and dismiss.
class _Header extends StatefulWidget {
  const _Header(this.shown);

  final Showing shown;

  @override
  State<_Header> createState() => _HeaderState();
}

class _HeaderState extends State<_Header> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final shown = widget.shown;
    return Box(
      style: BoxStyler()
          .padding(
            .symmetric(horizontal: TwSpacing.s4(), vertical: TwSpacing.s3()),
          )
          .border(.bottom(.color(GD.border()))),
      child: Row(
        spacing: 8,
        children: [
          // Back to the issue it was opened from (a sub-issue's parent).
          SignalBuilder(
            builder: (context) => issueView.back.value.isEmpty
                ? const SizedBox.shrink()
                : _SmallButton(Icons.chevronLeft, onPress: issueView.goBack),
          ),
          Expanded(
            child: Row(
              spacing: 4,
              children: [
                const GitIcon(Icons.book, size: 16, color: GD.mutedForeground),
                Flexible(child: _Muted(shown.repository)),
                SignalBuilder(
                  builder: (context) => Label(
                    switch (issueView.details.value) {
                      Ready(details: Details(:final number?)) => '#$number',
                      _ => '',
                    },
                    size: TwText.sm,
                    weight: medium,
                    color: GD.foregroundFaint,
                  ),
                ),
              ],
            ),
          ),
          if (shown.url case final url?)
            _SmallButton(Icons.open, onPress: () => openUrl(url)),
          Menu(
            controller: _menu,
            alignEnd: true,
            entries: () => [
              if (shown.url case final url?) ...[
                MenuItem(
                  'Copy link',
                  icon: Icons.link,
                  onSelect: () => copyLinks([url]),
                ),
                const MenuSeparator(),
              ],
              MenuItem(
                'Delete',
                icon: Icons.delete,
                destructive: true,
                onSelect: () => confirm(
                  title: 'Delete “${shown.title}”?',
                  onConfirm: issueView.delete,
                ),
              ),
            ],
            child: _SmallButton(Icons.more, onPress: _menu.open),
          ),
          _SmallButton(
            Icons.dismiss,
            key: const ValueKey('issue-close'),
            onPress: _close,
          ),
        ],
      ),
    );
  }
}

class _Main extends StatelessWidget {
  const _Main(this.shown, this.details, {super.key});

  final Showing shown;
  final Details details;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        _Title(shown, canEdit: details.viewerCanUpdate),
        _Description(shown, details),
        if (details.hasSubIssues) _SubIssues(openFirst(details.subIssues)),
        if (details.hasComments) ...[
          _Comments(details.comments),
          const _Composer(),
        ],
      ],
    ),
  );
}

/// The status circle (a sub-issue's marks it Done, or a Done one Todo) and
/// the title,
/// which turns into a field when pressed: its text wraps, and Return (or
/// pressing elsewhere) saves it.
class _Title extends StatefulWidget {
  const _Title(this.shown, {required this.canEdit});

  final Showing shown;
  final bool canEdit;

  @override
  State<_Title> createState() => _TitleState();
}

class _TitleState extends State<_Title> {
  final _draft = TextEditingController();
  final _focus = FocusNode();
  bool _editing = false;

  bool get _editable =>
      widget.canEdit && widget.shown.itemKind != ItemKind.pullRequest;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _save();
    });
  }

  @override
  void dispose() {
    _draft.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _save() {
    if (!_editing) return;
    setState(() => _editing = false);
    // A title is one line, however it was pasted.
    issueView.rename(_draft.text.replaceAll(RegExp(r'\s*\n\s*'), ' '));
  }

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 12,
    children: [
      Padding(
        // Level with the title's first 28pt line.
        padding: const EdgeInsets.only(top: 2),
        // A board's issue changes Status from the details column; only a
        // sub-issue (on no board) completes with a press.
        child: StatusCircle(
          widget.shown.kind,
          onPress: widget.shown.card == null ? issueView.toggleDone : null,
        ),
      ),
      Expanded(
        child: _editing
            ? GitTextField(
                controller: _draft,
                focusNode: _focus,
                autofocus: true,
                // Figma's `lg/semibold`.
                size: TwText.lg,
                weight: semibold,
                maxLines: null,
                onSubmitted: (_) => _save(),
                onEscape: () => setState(() => _editing = false),
              )
            : MouseRegion(
                cursor: _editable ? SystemMouseCursors.text : MouseCursor.defer,
                child: GestureDetector(
                  onTap: () {
                    if (!_editable) return;
                    _draft.text = widget.shown.title;
                    setState(() => _editing = true);
                  },
                  child: Label(
                    widget.shown.title,
                    size: TwText.lg,
                    weight: semibold,
                  ),
                ),
              ),
      ),
    ],
  );
}

/// A description box's height at least (`min-h-32`).
const _descriptionHeight = 128.0;

/// The description, as Markdown in a bordered box, edited in place: once
/// it differs from what GitHub has, Cancel and Save show. Markdown the
/// editor can't write back (tables, HTML, fenced code) is shown read-only.
class _Description extends StatefulWidget {
  const _Description(this.shown, this.details);

  final Showing shown;
  final Details details;

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  late final _editor = markdownController(widget.details.body);

  /// What GitHub has: the box differs from it once something is typed.
  late String _saved = widget.details.body;
  bool _dirty = false;

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  void _cancel() {
    _editor.text = _saved;
    setState(() => _dirty = false);
  }

  void _save() {
    final body = _editor.text;
    setState(() {
      _saved = body;
      _dirty = false;
    });
    issueView.setBody(body);
  }

  @override
  Widget build(BuildContext context) {
    final body = widget.details.body;
    final canEdit = widget.details.viewerCanUpdate && !widget.shown.pending;
    if (!canEdit) {
      return Box(
        style: textBoxFrame().constraints(.minHeight(_descriptionHeight)),
        child: body.trim().isEmpty
            ? const _Note('No description')
            : MarkdownView(body, compact: true),
      );
    }
    return TextBox(
      controller: _editor,
      hint: 'Add a description',
      minHeight: _descriptionHeight,
      showButtons: _dirty,
      onSubmit: () {
        if (_dirty) _save();
      },
      onChanged: () {
        final dirty = _editor.text != _saved;
        if (dirty != _dirty) setState(() => _dirty = dirty);
      },
      buttons: [
        Button('Cancel', variant: ButtonVariant.secondary, onPress: _cancel),
        Button('Save', onPress: _save),
      ],
    );
  }
}

/// "Sub-issues", how many are done and Add, over the list (`subs`, the open
/// ones above the Done ones).
class _SubIssues extends StatefulWidget {
  const _SubIssues(this.subs);

  final List<SubIssue> subs;

  @override
  State<_SubIssues> createState() => _SubIssuesState();
}

class _SubIssuesState extends State<_SubIssues> {
  bool _adding = false;

  @override
  Widget build(BuildContext context) {
    final subs = widget.subs;
    final done = subs.where((s) => s.closed).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          spacing: 8,
          children: [
            const _SectionTitle('Sub-issues'),
            Expanded(
              child: _Muted(subs.isEmpty ? '' : '$done of ${subs.length} done'),
            ),
            PressableBox(
              mouseCursor: buttonCursor,
              onPress: () => setState(() => _adding = true),
              style: BoxStyler()
                  .padding(.only(left: 6, right: 8, top: 4, bottom: 4))
                  .borderRadius(.all(TwRadius.md()))
                  .onHovered(.color(GD.secondary())),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  GitIcon(Icons.add, size: 16, color: GD.mutedForeground),
                  _Muted('Add'),
                ],
              ),
            ),
          ],
        ),
        if (subs.isNotEmpty || _adding)
          Box(
            style: BoxStyler()
                .borderRadius(.all(TwRadius.lg()))
                .border(.all(.color(GD.border())))
                .clipBehavior(Clip.antiAlias),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // A drop line above the first and below each: where a
                // dragged sub-issue would land.
                const _SubDropLine(null),
                for (final sub in subs) ...[
                  SubIssueTask(sub, key: ValueKey(sub.id)),
                  _SubDropLine(sub.id),
                ],
                if (_adding)
                  _NewSubIssue(onDone: () => setState(() => _adding = false)),
              ],
            ),
          ),
      ],
    );
  }
}

/// The line between sub-issues (green where a dragged one would land:
/// after the sub-issue `after`, or at the top).
class _SubDropLine extends StatelessWidget {
  const _SubDropLine(this.after);

  final String? after;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 0,
    child: OverflowBox(
      maxHeight: 2,
      child: SignalBuilder(
        builder: (context) => Box(
          style: BoxStyler()
              .height(2)
              .color(
                rowReorder.slot.value == (after,)
                    ? GD.success()
                    : const Color(0x00000000),
              ),
        ),
      ),
    ),
  );
}

/// The field a new sub-issue's title is typed in: Return opens it and
/// clears the field for the next; Escape (or leaving it empty) closes it.
class _NewSubIssue extends StatefulWidget {
  const _NewSubIssue({required this.onDone});

  final VoidCallback onDone;

  @override
  State<_NewSubIssue> createState() => _NewSubIssueState();
}

class _NewSubIssueState extends State<_NewSubIssue> {
  final _draft = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _draft.text.trim().isEmpty) widget.onDone();
    });
  }

  @override
  void dispose() {
    _draft.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        const GitIcon(Icons.add, color: GD.mutedForeground),
        Expanded(
          child: GitTextField(
            controller: _draft,
            focusNode: _focus,
            hint: 'Sub-issue title',
            autofocus: true,
            // Wraps; Return still opens it.
            maxLines: null,
            onSubmitted: (title) {
              issueView.addSubIssue(title.replaceAll(RegExp(r'\s*\n\s*'), ' '));
              _draft.clear();
              _focus.requestFocus();
            },
            onEscape: widget.onDone,
          ),
        ),
      ],
    ),
  );
}

class _Comments extends StatelessWidget {
  const _Comments(this.comments);

  final List<Comment> comments;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 16,
    children: [
      Row(
        spacing: 8,
        children: [
          const _SectionTitle('Comments'),
          _Muted(comments.isEmpty ? '' : '${comments.length}'),
        ],
      ),
      for (final c in comments) _CommentView(c, key: ValueKey(c.id)),
    ],
  );
}

/// A comment: avatar, author, when, and its Markdown. The user's own have a
/// menu to edit (in place) or delete them.
class _CommentView extends StatefulWidget {
  const _CommentView(this.comment, {super.key});

  final Comment comment;

  @override
  State<_CommentView> createState() => _CommentViewState();
}

class _CommentViewState extends State<_CommentView> {
  final _menu = MenuController();
  CodeForgeController? _editing;

  bool get _canEdit => widget.comment.viewerCanUpdate;

  @override
  void dispose() {
    _editing?.dispose();
    super.dispose();
  }

  void _stopEditing() {
    final editing = _editing;
    setState(() => _editing = null);
    // Once the box has let go of it.
    WidgetsBinding.instance.addPostFrameCallback((_) => editing?.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.comment;
    final author = c.author;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Avatar(login: author?.login ?? '', url: author?.avatarUrl, size: 32),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [
              Row(
                spacing: 8,
                children: [
                  Label(
                    author?.login ?? 'ghost',
                    size: TwText.sm,
                    weight: semibold,
                  ),
                  Expanded(child: _Muted('commented ${ago(c.createdAt)}')),
                  if (_canEdit || c.viewerCanDelete)
                    Menu(
                      controller: _menu,
                      alignEnd: true,
                      entries: _entries,
                      child: IconButton(
                        Icons.more,
                        size: 16,
                        padding: 0,
                        hover: GD.secondary,
                        color: GD.mutedForeground,
                        onPress: _menu.open,
                      ),
                    ),
                ],
              ),
              if (_editing case final editor?)
                TextBox(
                  controller: editor,
                  hint: 'Comment',
                  autofocus: true,
                  minHeight: 96,
                  onSubmit: () => _saveEdit(editor),
                  buttons: [
                    Button(
                      'Cancel',
                      variant: ButtonVariant.secondary,
                      onPress: _stopEditing,
                    ),
                    Button('Save', onPress: () => _saveEdit(editor)),
                  ],
                )
              else
                MarkdownView(c.body, compact: true),
            ],
          ),
        ),
      ],
    );
  }

  void _saveEdit(CodeForgeController editor) {
    final body = editor.text;
    _stopEditing();
    issueView.editComment(widget.comment.id, body);
  }

  List<MenuEntry> _entries() {
    final c = widget.comment;
    return [
      if (_canEdit)
        MenuItem(
          'Edit',
          icon: Icons.edit,
          onSelect: () => setState(() => _editing = markdownController(c.body)),
        ),
      if (_canEdit && c.viewerCanDelete) const MenuSeparator(),
      if (c.viewerCanDelete)
        MenuItem(
          'Delete',
          icon: Icons.delete,
          destructive: true,
          onSelect: () => confirm(
            title: 'Delete this comment?',
            onConfirm: () => issueView.deleteComment(c.id),
          ),
        ),
    ];
  }
}

/// The user's avatar and a box to comment in, with Comment.
class _Composer extends StatefulWidget {
  const _Composer();

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _editor = markdownController();
  bool _empty = true;
  bool _sending = false;

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _editor.text.trim();
    if (_sending || body.isEmpty) return;
    setState(() => _sending = true);
    final sent = await issueView.addComment(body);
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (sent) {
        _editor.text = '';
        _empty = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 12,
    children: [
      Avatar(login: userState.user.peek()?.login ?? '', size: 32),
      Expanded(
        child: TextBox(
          controller: _editor,
          hint: 'Leave a comment',
          onSubmit: _send,
          onChanged: () {
            final empty = _editor.text.trim().isEmpty;
            if (empty != _empty) setState(() => _empty = empty);
          },
          buttons: [
            Opacity(
              opacity: _empty || _sending ? 0.5 : 1,
              child: Button(
                _sending ? 'Commenting…' : 'Comment',
                onPress: _send,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// The details column: Status, Assignees, Repository, Opened.
class _Side extends StatelessWidget {
  const _Side(this.shown, this.details);

  final Showing shown;
  final Details details;

  @override
  Widget build(BuildContext context) {
    final author = details.author;
    final created = details.createdAt;
    final opened = switch ((author, created.isEmpty)) {
      (final a?, false) => 'by ${a.login}, ${date(created)}',
      (final a?, true) => 'by ${a.login}',
      (null, false) => date(created),
      (null, true) => '',
    };
    return Box(
      style: BoxStyler()
          .width(_sideWidth)
          .padding(.only(left: 16, right: 16, top: 20, bottom: 24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          _Detail('Status', _StatusPicker(shown)),
          _Detail(
            'Assignees',
            _Assignees(
              details.assignees,
              canEdit: details.viewerCanUpdate && !shown.pending,
            ),
          ),
          if (shown.repository.isNotEmpty)
            _Detail(
              'Repository',
              Row(
                spacing: 8,
                children: [
                  const GitIcon(Icons.book, size: 16),
                  Expanded(
                    child: Label(
                      shown.repository,
                      size: TwText.sm,
                      weight: medium,
                      maxLines: 1,
                    ),
                  ),
                ],
              ),
            ),
          if (opened.isNotEmpty) _Detail('Opened', _Muted(opened)),
        ],
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail(this.label, this.content);

  final String label;
  final Widget content;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Label(
        label,
        size: TwText.xs,
        weight: semibold,
        color: GD.mutedForeground,
      ),
      content,
    ],
  );
}

/// The issue's Status: pressed, a menu of its board's columns.
class _StatusPicker extends StatefulWidget {
  const _StatusPicker(this.shown);

  final Showing shown;

  @override
  State<_StatusPicker> createState() => _StatusPickerState();
}

class _StatusPickerState extends State<_StatusPicker> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final shown = widget.shown;
    return Menu(
      controller: _menu,
      entries: _entries,
      child: PressableBox(
        mouseCursor: buttonCursor,
        onPress: _menu.open,
        style: BoxStyler()
            .padding(
              .symmetric(
                horizontal: TwSpacing.s2(),
                vertical: TwSpacing.s1_5(),
              ),
            )
            .borderRadius(.all(TwRadius.md()))
            .color(GD.secondary())
            .onHovered(.color(GD.secondaryHover())),
        child: Row(
          spacing: 8,
          children: [
            StatusCircle(shown.kind, size: 16),
            Expanded(
              child: Label(
                shown.status,
                size: TwText.sm,
                weight: medium,
                maxLines: 1,
              ),
            ),
            const GitIcon(
              Icons.chevronUpDown,
              size: 16,
              color: GD.mutedForeground,
            ),
          ],
        ),
      ),
    );
  }

  List<MenuEntry> _entries() {
    final shown = widget.shown;
    final card = shown.card;
    // On no board: open or closed.
    if (card == null) {
      final closed = shown.kind == StatusKind.done;
      return [
        for (final (name, closes) in [('Open', false), ('Closed', true)])
          MenuItem(
            name,
            checked: closes == closed,
            onSelect: () {
              if (closes != closed) issueView.toggleDone();
            },
          ),
      ];
    }
    final repo = issues.find(card)?.repo;
    final statuses = repo == null
        ? const []
        : repositories.find(repo)?.statuses ?? const [];
    return [
      for (final s in statuses)
        MenuItem(
          s.name,
          checked: s.name == shown.status,
          onSelect: () => issues.setStatus(card, s.name),
        ),
    ];
  }
}

/// Who is assigned (each with a remove button), then Add assignee, whose
/// menu lists the repository's other assignable people.
class _Assignees extends StatefulWidget {
  const _Assignees(this.people, {required this.canEdit});

  final List<Person> people;
  final bool canEdit;

  @override
  State<_Assignees> createState() => _AssigneesState();
}

class _AssigneesState extends State<_Assignees> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      for (final person in widget.people)
        Row(
          spacing: 8,
          children: [
            Avatar(login: person.login, url: person.avatarUrl),
            Expanded(
              child: Label(
                person.login,
                size: TwText.sm,
                weight: medium,
                maxLines: 1,
              ),
            ),
            if (widget.canEdit)
              IconButton(
                Icons.dismiss,
                size: 16,
                padding: 0,
                hover: GD.secondary,
                color: GD.foregroundFaint,
                onPress: () => issueView.removeAssignee(person.id),
              ),
          ],
        ),
      if (widget.canEdit)
        // The open menu follows the people as they are listed.
        SignalBuilder(
          builder: (context) {
            issueView.assignable.value;
            issueView.assignableFailed.value;
            return Menu(
              controller: _menu,
              entries: _entries,
              child: PressableBox(
                mouseCursor: buttonCursor,
                onPress: () {
                  issueView.loadAssignable();
                  _menu.open();
                },
                style: BoxStyler()
                    .borderRadius(.all(TwRadius.md()))
                    .onHovered(.color(GD.secondary())),
                child: const Row(
                  spacing: 8,
                  children: [
                    SizedBox.square(
                      dimension: 24,
                      child: Center(
                        child: GitIcon(
                          Icons.personAdd,
                          size: 16,
                          color: GD.mutedForeground,
                        ),
                      ),
                    ),
                    _Muted('Add assignee'),
                  ],
                ),
              ),
            );
          },
        ),
    ],
  );

  List<MenuEntry> _entries() {
    final assigned = {for (final p in widget.people) p.id};
    return switch (issueView.assignable.peek()) {
      null when issueView.assignableFailed.peek() => const [
        MenuTitle('Could not load people'),
      ],
      null => const [MenuTitle('Loading…')],
      final people => switch ([
        for (final p in people)
          if (!assigned.contains(p.id))
            MenuItem(
              p.login,
              icon: Icons.person,
              onSelect: () => issueView.addAssignee(p),
            ),
      ]) {
        [] => const [MenuTitle('Everyone is assigned')],
        final others => others,
      },
    };
  }
}

// --- Pieces ------------------------------------------------------------------

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) =>
      Label(label, size: TwText.sm, weight: semibold);
}

class _Muted extends StatelessWidget {
  const _Muted(this.value);

  final String value;

  @override
  Widget build(BuildContext context) => Label(
    value,
    size: TwText.sm,
    weight: medium,
    color: GD.mutedForeground,
    maxLines: 1,
  );
}

class _Note extends StatelessWidget {
  const _Note(this.value, {this.padded = false});

  final String value;
  final bool padded;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all(padded ? 24 : 0),
    child: Label(value, weight: medium, color: GD.mutedForeground),
  );
}

class _SmallButton extends StatelessWidget {
  const _SmallButton(this.icon, {super.key, required this.onPress});

  final Icons icon;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) =>
      IconButton(icon, padding: 4, hover: GD.secondary, onPress: onPress);
}

// --- Dates -------------------------------------------------------------------

/// "just now", "5 minutes ago", "yesterday", "3 days ago", else the date.
String ago(String iso, {DateTime? now}) {
  final then = DateTime.tryParse(iso);
  if (then == null) return '';
  var s = (now ?? DateTime.now()).difference(then).inSeconds;
  if (s < 0) s = 0;
  String plural(int n, String unit) =>
      n == 1 ? '1 $unit ago' : '$n ${unit}s ago';
  return switch (s) {
    < 60 => 'just now',
    < 3600 => plural(s ~/ 60, 'minute'),
    < 86400 => plural(s ~/ 3600, 'hour'),
    < 172800 => 'yesterday',
    < 2592000 => plural(s ~/ 86400, 'day'),
    _ => 'on ${date(iso, now: now)}',
  };
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Dec 3", with the year when it isn't this one.
String date(String iso, {DateTime? now}) {
  final then = DateTime.tryParse(iso)?.toUtc();
  if (then == null) return '';
  final day = '${_months[then.month - 1]} ${then.day}';
  return then.year == (now ?? DateTime.now()).year ? day : '$day, ${then.year}';
}
