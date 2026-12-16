/// The prompt a deletion (or closing a busy terminal) waits on: what goes,
/// Cancel and the destructive button. Return confirms; Escape, Cancel or a press beside it keeps
/// everything as it was.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';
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
    this.onCancel,
  });

  final String title;
  final String message;

  /// The destructive button's label ("Delete").
  final String action;
  final VoidCallback onConfirm;

  /// Runs when it is turned down.
  final VoidCallback? onCancel;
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
  VoidCallback? onCancel,
}) {
  confirmation.value = Confirmation(
    title: title,
    message: message,
    action: action,
    onConfirm: onConfirm,
    onCancel: onCancel,
  );
}

void _cancel() {
  final waiting = confirmation.peek();
  confirmation.value = null;
  waiting?.onCancel?.call();
}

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
        child: RemixDialog(
          title: waiting.title,
          description: waiting.message,
          style: RemixDialogStyle(
            title: text(TwText.lg, weight: semibold),
            description: text(
              baseText,
              weight: medium,
              color: GD.mutedForeground,
            ).wrap(.padding(.only(top: 8))),
            actions: FlexBoxStyler()
                .mainAxisAlignment(.end)
                .spacing(8)
                .padding(.only(top: 24)),
          ).padding(.all(24)).constraints(.minWidth(double.infinity)),
          actions: [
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
      ),
    );
  }
}
