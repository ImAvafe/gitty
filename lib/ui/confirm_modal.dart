/// The prompt a deletion waits on: what goes, Cancel and the destructive
/// button. Return confirms; Escape, Cancel or a press beside it keeps
/// everything as it was.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:signals/signals_flutter.dart';

import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'modal.dart';

/// A deletion asking to go ahead.
class Confirmation {
  const Confirmation({
    required this.title,
    required this.message,
    required this.action,
    required this.onConfirm,
  });

  final String title;
  final String message;

  /// The destructive button's label ("Delete").
  final String action;
  final VoidCallback onConfirm;
}

/// The deletion the prompt shows, if one is waiting.
final confirmation = signal<Confirmation?>(null);

/// Asks before `onConfirm` runs: `title` ("Delete 3 tasks?") over
/// `message`, with `action` on the button that goes ahead.
void confirm({
  required String title,
  required VoidCallback onConfirm,
  String message = "This can't be undone.",
  String action = 'Delete',
}) {
  confirmation.value = Confirmation(
    title: title,
    message: message,
    action: action,
    onConfirm: onConfirm,
  );
}

void _cancel() => confirmation.value = null;

void _accept() {
  final waiting = confirmation.peek();
  confirmation.value = null;
  waiting?.onConfirm();
}

class ConfirmModal extends SignalWidget {
  const ConfirmModal({super.key});

  @override
  Widget build(BuildContext context) {
    final waiting = confirmation.value;
    if (waiting == null) return const SizedBox.shrink();
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): _accept,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): _accept,
      },
      child: ModalFrame(
        onClose: _cancel,
        width: 400,
        top: 160,
        border: true,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Label(waiting.title, size: TwText.lg, weight: semibold),
              Label(waiting.message, weight: medium, color: GD.mutedForeground),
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
                    waiting.action,
                    key: const ValueKey('confirm'),
                    variant: ButtonVariant.destructive,
                    onPress: _accept,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
