/// The prompt a doc's Save waits on: the commit message (`Update <path>`
/// to start with), Cancel and Commit. Return commits; Escape, Cancel or a
/// press beside it goes back to editing.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../state/docs.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'modal.dart';
import 'text_box.dart' show textBoxFrame;

class CommitModal extends SignalStatefulWidget {
  const CommitModal({super.key});

  @override
  State<CommitModal> createState() => _CommitModalState();
}

class _CommitModalState extends State<CommitModal> {
  final _message = TextEditingController();

  @override
  void initState() {
    super.initState();
    final pending = docs.pendingCommit.peek();
    if (pending != null) {
      _message.text = 'Update ${pending.doc.path}';
      _message.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _message.text.length,
      );
    }
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  void _commit() => docs.commit(_message.text);

  @override
  Widget build(BuildContext context) {
    final pending = docs.pendingCommit.value;
    if (pending == null) return const SizedBox.shrink();
    return ModalFrame(
      onClose: docs.cancelCommit,
      width: 440,
      top: 160,
      border: true,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            const Label('Commit changes', size: TwText.lg, weight: semibold),
            Label(
              'Commits ${pending.doc.path} to ${pending.branch} on GitHub.',
              weight: medium,
              color: GD.mutedForeground,
            ),
            const SizedBox(height: 4),
            Box(
              style: textBoxFrame(),
              child: GitTextField(
                controller: _message,
                hint: 'Commit message',
                autofocus: true,
                onSubmitted: (_) => _commit(),
                onEscape: docs.cancelCommit,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                Button(
                  'Cancel',
                  variant: ButtonVariant.secondary,
                  onPress: docs.cancelCommit,
                ),
                Button(
                  'Commit',
                  key: const ValueKey('commit'),
                  onPress: _commit,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
