// Renders assets/tray_icon.png (the menu bar icon: the book, black on
// clear, as a template image) from the icon set. It writes the file only
// when asked; after changing the icon, run
// `RENDER_TRAY_ICON=1 flutter test test/tool/render_tray_icon_test.dart`.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitdash/ui/icon.dart';

void main() {
  test('renders the tray icon', () async {
    // 18pt at 2x, the menu bar's size.
    const size = 36.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    paintIcon(canvas, Icons.book, size, const Color(0xFF000000));
    final image = await recorder.endRecording().toImage(
      size.toInt(),
      size.toInt(),
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('assets/tray_icon.png').writeAsBytesSync(png!.buffer.asUint8List());
  }, skip: !Platform.environment.containsKey('RENDER_TRAY_ICON'));
}
