/// Docs: the markdown files GitDash shows. None yet.
library;

import 'package:signals/signals_flutter.dart';

class Doc {
  const Doc({required this.path, required this.title});

  /// The markdown file.
  final String path;
  final String title;
}

final docs = Docs._();

class Docs {
  Docs._();

  final list = signal<List<Doc>>(const []);
}
