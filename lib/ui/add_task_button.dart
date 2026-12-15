/// Figma "AddTaskButton": "Add issue" under a board column ("Add task"
/// under the Inbox's list, which adds an open draft). Pressed, it
/// turns into a title field: Return opens the issue on GitHub in that
/// column and clears the field for the next one; Escape, or leaving it
/// empty, puts the button back.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';

import '../state/issues.dart';
import '../state/repositories.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'icon.dart';

class AddTaskButton extends StatefulWidget {
  const AddTaskButton({super.key, required this.repo, required this.status});

  final RepoId repo;
  final String status;

  @override
  State<AddTaskButton> createState() => _AddTaskButtonState();
}

class _AddTaskButtonState extends State<AddTaskButton> {
  final _draft = TextEditingController();
  final _focus = FocusNode();
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _draft.text.trim().isEmpty) _stop();
    });
  }

  @override
  void dispose() {
    _draft.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _stop() {
    if (!mounted) return;
    _draft.clear();
    setState(() => _editing = false);
  }

  void _submit(String title) {
    // A title is one line, however it was pasted.
    title = title.replaceAll(RegExp(r'\s*\n\s*'), ' ');
    if (title.trim().isNotEmpty) issues.add(widget.repo, widget.status, title);
    _draft.clear();
    _focus.requestFocus();
  }

  static final _row = BoxStyler()
      .padding(.symmetric(horizontal: TwSpacing.s3(), vertical: TwSpacing.s2()))
      .borderRadius(.all(TwRadius.lg()));

  bool get _inbox => widget.repo == RepoId.inbox;

  @override
  Widget build(BuildContext context) {
    if (!_editing) {
      return PressableBox(
        mouseCursor: buttonCursor,
        onPress: () => setState(() => _editing = true),
        style: _row.onHovered(.color(GD.accent())),
        child: Row(
          spacing: 8,
          children: [
            const GitIcon(Icons.add),
            Label(
              _inbox ? 'Add task' : 'Add issue',
              weight: medium,
              color: GD.mutedForeground,
            ),
          ],
        ),
      );
    }

    return Box(
      style: _row
          // The ring's border, inside the box's own size.
          .border(.all(.color(GD.ring())))
          .color(GD.card()),
      child: Row(
        // The icon stays by the first line as the title wraps.
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          const GitIcon(Icons.add),
          Expanded(
            child: GitTextField(
              controller: _draft,
              focusNode: _focus,
              hint: _inbox ? 'Task title' : 'Issue title',
              autofocus: true,
              // A long title wraps as it will on the card; Return still
              // opens it.
              maxLines: null,
              onSubmitted: _submit,
              onEscape: _stop,
            ),
          ),
        ],
      ),
    );
  }
}
