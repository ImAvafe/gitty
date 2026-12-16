/// The prompt a new doc or folder waits on: its name, Cancel and Create.
/// Return creates; Escape, Cancel or a press beside it makes nothing.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'modal.dart';
import 'text_box.dart' show textBoxFrame;

/// A name being asked for.
class NameRequest {
  const NameRequest({
    required this.title,
    required this.message,
    required this.hint,
    required this.onSubmit,
  });

  final String title;
  final String message;
  final String hint;
  final ValueChanged<String> onSubmit;
}

/// The name the prompt asks for, if one is waiting.
final nameRequest = signal<NameRequest?>(null);

void _cancel() => nameRequest.value = null;

class NameModal extends SignalStatefulWidget {
  const NameModal({super.key});

  @override
  State<NameModal> createState() => _NameModalState();
}

class _NameModalState extends State<NameModal> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final request = nameRequest.peek();
    if (request == null || _name.text.trim().isEmpty) return;
    nameRequest.value = null;
    request.onSubmit(_name.text);
  }

  @override
  Widget build(BuildContext context) {
    final request = nameRequest.value;
    if (request == null) return const SizedBox.shrink();
    return ModalFrame(
      onClose: _cancel,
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
            Label(request.title, size: TwText.lg, weight: semibold),
            Label(request.message, weight: medium, color: GD.mutedForeground),
            const SizedBox(height: 4),
            Box(
              style: textBoxFrame(),
              child: GitTextField(
                controller: _name,
                hint: request.hint,
                autofocus: true,
                onSubmitted: (_) => _submit(),
                onEscape: _cancel,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                const Button(
                  'Cancel',
                  variant: ButtonVariant.secondary,
                  onPress: _cancel,
                ),
                Button(
                  'Create',
                  key: const ValueKey('create'),
                  onPress: _submit,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
