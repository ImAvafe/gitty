/// The app's icons: Fluent UI System Icons from `fluentui_system_icons`,
/// in the variant (16, 20 or 24) nearest the size they are drawn at. The
/// GitHub mark, which Fluent doesn't have, is drawn from its SVG path data.
library;

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:path_parsing/path_parsing.dart';

import '../theme/gitdash_theme.dart';

/// The icons there are.
enum Icons {
  search({
    16: FluentIcons.search_16_regular,
    20: FluentIcons.search_20_regular,
    24: FluentIcons.search_24_regular,
  }),
  inbox({
    16: FluentIcons.mail_inbox_16_regular,
    20: FluentIcons.mail_inbox_20_regular,
    24: FluentIcons.mail_inbox_24_regular,
  }),
  person({
    16: FluentIcons.person_16_regular,
    20: FluentIcons.person_20_regular,
    24: FluentIcons.person_24_regular,
  }),
  book({
    16: FluentIcons.book_16_regular,
    20: FluentIcons.book_20_regular,
    24: FluentIcons.book_24_regular,
  }),
  bookStar({
    20: FluentIcons.book_star_20_regular,
    24: FluentIcons.book_star_24_regular,
  }),
  trendSparkle({
    20: FluentIcons.arrow_trending_sparkle_20_regular,
    24: FluentIcons.arrow_trending_sparkle_24_regular,
  }, color: Color(0xFF34D399)),
  bell({
    16: FluentIcons.alert_16_regular,
    20: FluentIcons.alert_20_regular,
    24: FluentIcons.alert_24_regular,
  }),
  sidebar({
    16: FluentIcons.panel_left_16_regular,
    20: FluentIcons.panel_left_20_regular,
    24: FluentIcons.panel_left_24_regular,
  }),
  more({
    16: FluentIcons.more_horizontal_16_regular,
    20: FluentIcons.more_horizontal_20_regular,
    24: FluentIcons.more_horizontal_24_regular,
  }),
  add({
    16: FluentIcons.add_16_regular,
    20: FluentIcons.add_20_regular,
    24: FluentIcons.add_24_regular,
  }, color: Color(0xFF10B981)),
  dot({
    16: FluentIcons.circle_16_regular,
    20: FluentIcons.circle_20_regular,
    24: FluentIcons.circle_24_regular,
  }),
  chevron({
    16: FluentIcons.chevron_right_16_regular,
    20: FluentIcons.chevron_right_20_regular,
    24: FluentIcons.chevron_right_24_regular,
  }),
  dismiss({
    16: FluentIcons.dismiss_16_regular,
    20: FluentIcons.dismiss_20_regular,
    24: FluentIcons.dismiss_24_regular,
  }),
  github({}),
  star({
    16: FluentIcons.star_16_regular,
    20: FluentIcons.star_20_regular,
    24: FluentIcons.star_24_regular,
  }),
  starOff({
    16: FluentIcons.star_off_16_regular,
    20: FluentIcons.star_off_20_regular,
    24: FluentIcons.star_off_24_regular,
  }),
  checkmark({
    16: FluentIcons.checkmark_16_regular,
    20: FluentIcons.checkmark_20_regular,
    24: FluentIcons.checkmark_24_regular,
  }, color: Color(0xFF10B981)),
  lock({
    16: FluentIcons.lock_closed_16_regular,
    20: FluentIcons.lock_closed_20_regular,
    24: FluentIcons.lock_closed_24_regular,
  }),
  delete({
    16: FluentIcons.delete_16_regular,
    20: FluentIcons.delete_20_regular,
    24: FluentIcons.delete_24_regular,
  }),
  arrowExit({20: FluentIcons.arrow_exit_20_regular}),
  open({
    16: FluentIcons.open_16_regular,
    20: FluentIcons.open_20_regular,
    24: FluentIcons.open_24_regular,
  }),
  personAdd({
    16: FluentIcons.person_add_16_regular,
    20: FluentIcons.person_add_20_regular,
    24: FluentIcons.person_add_24_regular,
  }),
  complete({
    16: FluentIcons.checkmark_circle_16_regular,
    20: FluentIcons.checkmark_circle_20_regular,
    24: FluentIcons.checkmark_circle_24_regular,
  }),
  reopen({
    16: FluentIcons.arrow_counterclockwise_16_regular,
    20: FluentIcons.arrow_counterclockwise_20_regular,
    24: FluentIcons.arrow_counterclockwise_24_regular,
  }),
  link({
    16: FluentIcons.link_16_regular,
    20: FluentIcons.link_20_regular,
    24: FluentIcons.link_24_regular,
  }),
  edit({
    16: FluentIcons.edit_16_regular,
    20: FluentIcons.edit_20_regular,
    24: FluentIcons.edit_24_regular,
  }),
  chevronLeft({
    16: FluentIcons.chevron_left_16_regular,
    20: FluentIcons.chevron_left_20_regular,
    24: FluentIcons.chevron_left_24_regular,
  }),
  panelRight({
    16: FluentIcons.panel_right_16_regular,
    20: FluentIcons.panel_right_20_regular,
    24: FluentIcons.panel_right_24_regular,
  }),
  panelBottom({
    16: FluentIcons.panel_bottom_20_regular,
    20: FluentIcons.panel_bottom_20_regular,
  }),
  arrowUp({
    16: FluentIcons.arrow_up_16_regular,
    20: FluentIcons.arrow_up_20_regular,
    24: FluentIcons.arrow_up_24_regular,
  }),
  eye({
    16: FluentIcons.eye_16_regular,
    20: FluentIcons.eye_20_regular,
    24: FluentIcons.eye_24_regular,
  }),
  folder({
    16: FluentIcons.folder_16_regular,
    20: FluentIcons.folder_20_regular,
    24: FluentIcons.folder_24_regular,
  }),
  folderOpen({
    16: FluentIcons.folder_open_16_regular,
    20: FluentIcons.folder_open_20_regular,
    24: FluentIcons.folder_open_24_regular,
  }),
  document({
    16: FluentIcons.document_16_regular,
    20: FluentIcons.document_20_regular,
    24: FluentIcons.document_24_regular,
  }),
  chevronUpDown({
    16: FluentIcons.chevron_up_down_16_regular,
    20: FluentIcons.chevron_up_down_20_regular,
    24: FluentIcons.chevron_up_down_24_regular,
  });

  const Icons(this._variants, {this.color});

  /// The Fluent glyph drawn at each of its sizes.
  final Map<int, IconData> _variants;

  /// Its own color (the green add and checkmark, the trend sparkle); null
  /// for a monochrome icon, tinted with the theme's `icon` color.
  final Color? color;

  /// The variant nearest `size`, the larger one on a tie.
  IconData glyphFor(double size) {
    final sizes = _variants.keys.toList()..sort();
    var best = sizes.first;
    for (final s in sizes) {
      if ((s - size).abs() <= (best - size).abs()) best = s;
    }
    return _variants[best]!;
  }
}

/// An icon `size` points square: a monochrome one in the theme's icon
/// color unless `color` gives another, a colored one in its own colors.
class GitIcon extends StatelessWidget {
  const GitIcon(this.icon, {super.key, this.size = 24, this.color});

  final Icons icon;
  final double size;

  /// Its tint; null for the theme's icon color (or a colored icon's own).
  final ColorToken? color;

  @override
  Widget build(BuildContext context) {
    final paint =
        color?.resolve(context) ?? icon.color ?? GD.icon.resolve(context);
    if (icon == Icons.github) {
      return SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _GithubPainter(paint)),
      );
    }
    return Icon(icon.glyphFor(size), size: size, color: paint);
  }
}

/// GitHub's mark (16pt viewBox), which Fluent doesn't have.
const _githubPath =
    'M8 0c4.42 0 8 3.58 8 8a8.013 8.013 0 0 1-5.45 7.59c-.4.08-.55-.17-.55-.38 0-.27.01-1.13.01-2.2 0-.75-.25-1.23-.54-1.48 1.78-.2 3.65-.88 3.65-3.95 0-.88-.31-1.59-.82-2.15.08-.2.36-1.02-.08-2.12 0 0-.67-.22-2.2.82-.64-.18-1.32-.27-2-.27-.68 0-1.36.09-2 .27-1.53-1.03-2.2-.82-2.2-.82-.44 1.1-.16 1.92-.08 2.12-.51.56-.82 1.28-.82 2.15 0 3.06 1.86 3.75 3.64 3.95-.23.2-.44.55-.51 1.07-.46.21-1.61.55-2.33-.66-.15-.24-.6-.83-1.23-.82-.67.01-.27.38.01.53.34.19.73.9.82 1.13.16.45.68 1.31 2.69.94 0 .67.01 1.3.01 1.49 0 .21-.15.45-.55.38A7.995 7.995 0 0 1 0 8c0-4.42 3.58-8 8-8Z';

final Path _github = () {
  final path = Path();
  writeSvgPathDataToPath(_githubPath, _Proxy(path));
  return path;
}();

class _Proxy extends PathProxy {
  _Proxy(this.path);

  final Path path;

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);

  @override
  void lineTo(double x, double y) => path.lineTo(x, y);

  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => path.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void close() => path.close();
}

class _GithubPainter extends CustomPainter {
  _GithubPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 16);
    canvas.drawPath(_github, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GithubPainter old) => old.color != color;
}
