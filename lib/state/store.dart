/// What GitDash keeps on the device between runs: the added repositories,
/// their GitDash Projects, which are favorites and the names they were
/// given, and the appearance, as
/// JSON in the app's data directory (`~/Library/Application
/// Support/io.github.imavafe.GitDash`, inside the app's sandbox
/// container). The GitHub token is not here: it is in the Keychain
/// (`github/native.dart`).
library;

import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

const _file = 'gitdash.json';

class Saved {
  Saved({List<SavedRepository>? repositories, this.appearance})
    : repositories = repositories ?? [];

  factory Saved.fromJson(Map<String, dynamic> json) => Saved(
    repositories: [
      for (final r in (json['repositories'] as List? ?? const []))
        SavedRepository.fromJson(r as Map<String, dynamic>),
    ],
    appearance: json['appearance'] as String?,
  );

  List<SavedRepository> repositories;

  /// `"system"` (or null), `"light"` or `"dark"`.
  String? appearance;

  Map<String, dynamic> toJson() => {
    'repositories': [for (final r in repositories) r.toJson()],
    'appearance': appearance,
  };
}

class SavedRepository {
  const SavedRepository({
    required this.nameWithOwner,
    required this.repositoryId,
    required this.projectId,
    this.favorite = false,
    this.label,
  });

  factory SavedRepository.fromJson(Map<String, dynamic> json) =>
      SavedRepository(
        nameWithOwner: json['name_with_owner'] as String,
        repositoryId: json['repository_id'] as String,
        projectId: json['project_id'] as String?,
        favorite: json['favorite'] as bool? ?? false,
        label: json['label'] as String?,
      );

  /// `owner/name`.
  final String nameWithOwner;

  /// The repository's node id.
  final String repositoryId;

  /// Its GitDash Project's node id.
  final String? projectId;
  final bool favorite;

  /// The name GitDash shows for it, if it was renamed (only in GitDash).
  final String? label;

  Map<String, dynamic> toJson() => {
    'name_with_owner': nameWithOwner,
    'repository_id': repositoryId,
    'project_id': projectId,
    'favorite': favorite,
    'label': ?label,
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

/// What was saved; nothing on the first run (or if the file is unreadable).
Saved load() {
  final path = _path();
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
