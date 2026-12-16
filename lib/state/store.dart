/// What GitDash keeps on the device between runs: what GitHub Projects
/// can't hold. That is the boards' order in the sidebar and which are
/// favorites (by their GitDash Project's node id), and the appearance, as
/// JSON in the app's data directory (`~/Library/Application
/// Support/io.github.imavafe.GitDash`). Which repositories are added, and what they are called, are
/// on GitHub (`state/repositories.dart`). The GitHub token is not here:
/// it is in the Keychain (`github/native.dart`).
library;

import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

const _file = 'gitdash.json';

class Saved {
  Saved({List<SavedBoard>? boards, this.appearance}) : boards = boards ?? [];

  factory Saved.fromJson(Map<String, dynamic> json) => Saved(
    boards: [
      // `repositories` is what was saved before the boards were on GitHub.
      for (final b
          in (json['boards'] ?? json['repositories'] ?? const []) as List)
        ?SavedBoard.fromJson(b as Map<String, dynamic>),
    ],
    appearance: json['appearance'] as String?,
  );

  /// The boards, in the sidebar's order.
  List<SavedBoard> boards;

  /// `"system"` (or null), `"light"` or `"dark"`.
  String? appearance;

  Map<String, dynamic> toJson() => {
    'boards': [for (final b in boards) b.toJson()],
    'appearance': appearance,
  };
}

/// A board: its GitDash Project, and whether it is a favorite.
class SavedBoard {
  const SavedBoard({
    required this.projectId,
    this.favorite = false,
    this.unmarked,
  });

  /// Null for one saved with no Project.
  static SavedBoard? fromJson(Map<String, dynamic> json) {
    final projectId = json['project_id'] as String?;
    if (projectId == null) return null;
    final legacy = json['name_with_owner'] as String?;
    return SavedBoard(
      projectId: projectId,
      favorite: json['favorite'] as bool? ?? false,
      unmarked: legacy == null
          ? null
          : (nameWithOwner: legacy, label: json['label'] as String?),
    );
  }

  /// Its GitDash Project's node id.
  final String projectId;
  final bool favorite;

  /// A board added before GitDash Projects were marked on GitHub, until it
  /// is: its repository (`owner/name`) and the name it was given in GitDash
  /// (which becomes its Project's title).
  final ({String nameWithOwner, String? label})? unmarked;

  Map<String, dynamic> toJson() => {
    'project_id': projectId,
    'favorite': favorite,
    if (unmarked case final u?) ...{
      'name_with_owner': u.nameWithOwner,
      'label': ?u.label,
    },
  };
}

/// Where tests keep what is saved, instead of the user's data directory.
@visibleForTesting
File? testFile;

File? _path() {
  if (testFile case final file?) return file;
  final home = Platform.environment['HOME'];
  if (home == null) return null;
  return File(
    '$home/Library/Application Support/io.github.imavafe.GitDash/$_file',
  );
}

/// Where `home`'s sandbox container kept the file, while the app was
/// sandboxed.
@visibleForTesting
File containerFile(String home) => File(
  '$home/Library/Containers/io.github.imavafe.gitdash/Data/Library/'
  'Application Support/io.github.imavafe.GitDash/$_file',
);

/// Copies what a sandboxed GitDash saved to `path`, if nothing is there yet.
@visibleForTesting
void migrate(File old, File path) {
  try {
    if (path.existsSync() || !old.existsSync()) return;
    path.parent.createSync(recursive: true);
    old.copySync(path.path);
  } catch (e) {
    developer.log('store: could not copy ${old.path}: $e', name: 'gitdash');
  }
}

/// `name` in the app's data directory, for what is kept in a file of its
/// own.
File? dataFile(String name) {
  final path = _path();
  return path == null ? null : File('${path.parent.path}/$name');
}

/// What was saved; nothing on the first run (or if the file is unreadable).
Saved load() {
  final path = _path();
  final home = Platform.environment['HOME'];
  if (testFile == null && path != null && home != null) {
    migrate(containerFile(home), path);
  }
  if (path == null || !path.existsSync()) return Saved();
  try {
    return Saved.fromJson(
      jsonDecode(path.readAsStringSync()) as Map<String, dynamic>,
    );
  } catch (e) {
    developer.log('store: ${path.path} is not readable: $e', name: 'gitdash');
    return Saved();
  }
}

/// Changes what is saved: `f` gets it as it is on disk.
void update(void Function(Saved saved) f) {
  final saved = load();
  f(saved);
  _save(saved);
}

/// Saves `saved`, replacing the file whole (written beside it, then renamed
/// over it, so a crash leaves the old file or the new one).
void _save(Saved saved) {
  final path = _path();
  if (path == null) {
    developer.log('store: no data directory', name: 'gitdash');
    return;
  }
  try {
    path.parent.createSync(recursive: true);
    final temporary = File('${path.path}.tmp');
    temporary.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(saved.toJson()),
    );
    temporary.renameSync(path.path);
  } catch (e) {
    developer.log('store: could not save ${path.path}: $e', name: 'gitdash');
  }
}
