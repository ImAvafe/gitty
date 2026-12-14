/// The Figma file's icons (page "Icons"), drawn from their SVG path data
/// (`icon_data.dart`) with `path_parsing`, so the app needs no SVG package.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:path_parsing/path_parsing.dart';

import '../theme/gitdash_theme.dart';

part 'icon_data.dart';

class _IconData {
  const _IconData({
    required this.viewBox,
    required this.size,
    required this.mirror,
    required this.color,
    required this.path,
  });

  /// The SVG's viewBox side.
  final double viewBox;

  /// Its natural size, in points.
  final double size;

  /// Drawn mirrored left to right (chevron-left).
  final bool mirror;

  /// Its own color (the green add, the trend sparkle); null for a
  /// monochrome icon, tinted with the theme's `icon` color.
  final Color? color;
  final String path;
}

/// The icons there are.
enum Icons {
  search,
  inbox,
  person,
  book,
  bookStar('book-star'),
  trendSparkle('trend-sparkle'),
  bell,
  sidebar,
  more,
  add,
  dot,
  chevron,
  dismiss,
  github,
  star,
  starOff('star-off'),
  checkmark,
  lock,
  delete,
  arrowExit('arrow-exit'),
  open,
  personAdd('person-add'),
  edit,
  chevronLeft('chevron-left'),
  chevronUpDown('chevron-up-down');

  const Icons([this._file]);

  final String? _file;

  String get file => _file ?? name;
}

final _paths = <Icons, Path>{};

Path _pathOf(Icons icon, _IconData data) => _paths.putIfAbsent(icon, () {
  final path = Path();
  writeSvgPathDataToPath(data.path, _Proxy(path));
  return path;
});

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
    final tint = color?.resolve(context);
    if (icon == Icons.dot) {
      return SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _DotPainter(tint ?? const Color(0xFFD1D5DB)),
        ),
      );
    }
    final data = _icons[icon.file]!;
    final paint = tint ?? data.color ?? GD.icon.resolve(context);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _IconPainter(_pathOf(icon, data), data, paint),
      ),
    );
  }
}

/// Paints a monochrome `icon` (not [Icons.dot]) `size` points square onto
/// `canvas` in `color`: the menu bar icon's renderer uses it.
void paintIcon(Canvas canvas, Icons icon, double size, Color color) {
  final data = _icons[icon.file]!;
  _IconPainter(
    _pathOf(icon, data),
    data,
    color,
  ).paint(canvas, Size.square(size));
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.path, this.data, this.color);

  final Path path;
  final _IconData data;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // The SVG's natural size, centered (github.svg is 16 drawn at 20), scaled
    // to the icon's size.
    final scale = size.width / data.viewBox;
    canvas.save();
    canvas.scale(scale);
    if (data.mirror) {
      canvas.translate(data.viewBox, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.path != path || old.color != color;
}

/// `dot.svg`: a ring, 2pt wide inside a 24pt circle.
class _DotPainter extends CustomPainter {
  _DotPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width / 12;
    canvas.drawCircle(
      size.center(Offset.zero),
      size.width / 2 - stroke / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_DotPainter old) => old.color != color;
}
