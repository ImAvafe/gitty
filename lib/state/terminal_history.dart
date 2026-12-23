/// A terminal's old output as text that draws it again, colors and all.
library;

import 'package:xterm2/core.dart';

/// The most lines a tab keeps between runs.
const _maxLines = 2000;

/// What is above the cursor's line on `terminal`'s main screen (not a full
/// screen program's): the prompt it waits at is left out, the next shell
/// prints its own.
String terminalHistory(Terminal terminal) {
  final buffer = terminal.mainBuffer;
  final lines = buffer.lines;
  var end = buffer.absoluteCursorY.clamp(0, lines.length);
  // All of the prompt's line, if it wraps.
  while (end > 0 && end < lines.length && lines[end].isWrapped) {
    end--;
  }
  while (end > 0 && lines[end - 1].getTrimmedLength() == 0) {
    end--;
  }
  final start = end > _maxLines ? end - _maxLines : 0;

  final out = StringBuffer();
  var style = '';
  for (var y = start; y < end; y++) {
    final line = lines[y];
    // A wrapped line goes on from the last: the screen wraps it again.
    if (y > start && !line.isWrapped) {
      if (style.isNotEmpty) out.write('\x1b[0m');
      style = '';
      out.write('\r\n');
    }
    final length = line.getTrimmedLength();
    for (var x = 0; x < length; x++) {
      final next = _style(
        line.getForeground(x),
        line.getBackground(x),
        line.getAttributes(x),
      );
      if (next != style) {
        out.write('\x1b[0${next}m');
        style = next;
      }
      final code = line.getCodePoint(x);
      out.writeCharCode(code == 0 ? 0x20 : code);
      // A wide character takes the next cell too.
      if (line.getWidth(x) == 2) x++;
    }
  }
  if (style.isNotEmpty) out.write('\x1b[0m');
  return out.toString();
}

/// A cell's colors and attributes as SGR parameters, each after a `;`.
String _style(int foreground, int background, int attributes) => [
  for (final (flag, code) in const [
    (CellAttr.bold, 1),
    (CellAttr.faint, 2),
    (CellAttr.italic, 3),
    (CellAttr.underline, 4),
    (CellAttr.blink, 5),
    (CellAttr.inverse, 7),
    (CellAttr.invisible, 8),
    (CellAttr.strikethrough, 9),
  ])
    if (attributes & flag != 0) ';$code',
  _color(foreground, 30),
  _color(background, 40),
].join();

/// `color` as SGR parameters: `base` is 30 for text, 40 for behind it.
String _color(int color, int base) {
  final value = color & CellColor.valueMask;
  return switch (color & CellColor.typeMask) {
    CellColor.named => ';${value < 8 ? base + value : base + 52 + value}',
    CellColor.palette => ';${base + 8};5;$value',
    CellColor.rgb =>
      ';${base + 8};2;${value >> 16};${value >> 8 & 0xFF};${value & 0xFF}',
    _ => '',
  };
}
