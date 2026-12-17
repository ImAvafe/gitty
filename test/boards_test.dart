import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gitty/github/api.dart' as api;
import 'package:gitty/state/store.dart' as store;

void main() {
  test("a Project's short description marks it as a repository's board", () {
    final description = api.gittyDescription('ImAvafe/gitty');
    expect(description, 'Gitty board for ImAvafe/gitty');
    expect(api.markedRepository(description), 'ImAvafe/gitty');
    expect(api.markedRepository('$description\nNotes'), 'ImAvafe/gitty');
    expect(api.markedRepository('My board'), isNull);
    expect(api.markedRepository('Gitty board for nobody'), isNull);
    expect(api.markedRepository(null), isNull);
  });

  test('a Project GitDash marked is still a board', () {
    expect(
      api.markedRepository('GitDash board for ImAvafe/gitty'),
      'ImAvafe/gitty',
    );
    expect(api.markedRepository('GitDash board for nobody'), isNull);
  });

  test("a draft's link opens its item in its Project's side panel", () {
    expect(
      api.draftUrl('https://github.com/users/ImAvafe/projects/3', 42),
      'https://github.com/users/ImAvafe/projects/3?pane=issue&itemId=42',
    );
    expect(api.draftUrl(null, 42), isNull);
    expect(
      api.draftUrl('https://github.com/users/ImAvafe/projects/3', null),
      isNull,
    );
  });

  group('saved boards', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('gitty-store');
      store.testFile = File('${dir.path}/gitty.json');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('those saved before boards were on GitHub are read, to mark', () {
      store.testFile!.writeAsStringSync(
        jsonEncode({
          'repositories': [
            {
              'name_with_owner': 'ImAvafe/gitty',
              'repository_id': 'R1',
              'project_id': 'P1',
              'favorite': true,
            },
            {
              'name_with_owner': 'ImAvafe/avafe.dev',
              'repository_id': 'R2',
              'project_id': 'P2',
              'label': 'Website',
            },
            {'name_with_owner': 'ImAvafe/gone', 'repository_id': 'R3'},
          ],
          'appearance': 'dark',
        }),
      );
      final saved = store.load();
      expect([for (final b in saved.boards) b.projectId], ['P1', 'P2']);
      expect(saved.boards.first.favorite, isTrue);
      expect(saved.boards.last.unmarked?.nameWithOwner, 'ImAvafe/avafe.dev');
      expect(saved.boards.last.unmarked?.label, 'Website');
      expect(saved.appearance, 'dark');
    });

    test('a marked board keeps only its Project and whether it is a '
        'favorite', () {
      store.update(
        (saved) => saved.boards = [
          const store.SavedBoard(projectId: 'P1', favorite: true),
        ],
      );
      final json = jsonDecode(store.testFile!.readAsStringSync()) as Map;
      expect(json['boards'], [
        {'project_id': 'P1', 'favorite': true},
      ]);
      expect(json.containsKey('repositories'), isFalse);
    });
  });
}
