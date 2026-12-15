import 'package:appflowy_editor/appflowy_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitdash/ui/text_box.dart';

void main() {
  test('Markdown goes through the editor unchanged', () {
    for (final source in [
      'Plain text.',
      '# Title\n\nA **bold** and _italic_ `code` [link](https://github.com).',
      '- one\n- two',
      '1. one\n2. two',
      '> quoted',
      '- [ ] todo\n- [x] done',
    ]) {
      final once = markdownOf(editorOf(source));
      expect(markdownOf(editorOf(once)), once, reason: source);
    }
    expect(markdownOf(editorOf('')), '');
  });

  test('editsLossily', () {
    expect(editsLossily('Just text\n- a list'), isFalse);
    expect(editsLossily('<!-- template -->\nHi'), isTrue);
    expect(editsLossily('| a | b |\n|---|---|\n| 1 | 2 |'), isTrue);
    expect(editsLossily('<details>x</details>'), isTrue);
    expect(editsLossily('```dart\nmain() {}\n```'), isTrue);
  });

  test('an edit reads back as Markdown', () async {
    final editor = editorOf('Hello');
    final first = editor.document.root.children.first;
    editor.selection = Selection.collapsed(
      Position(path: first.path, offset: 5),
    );
    await editor.insertTextAtCurrentSelection(' **world**');
    expect(markdownOf(editor), 'Hello **world**');
  });
}
