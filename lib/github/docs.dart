/// A repository's Markdown docs on its default branch: listing them, reading
/// one, and committing an edit. The file list comes from the REST API (its
/// tree endpoint lists a whole tree in one call); the rest is GraphQL.
library;

import 'dart:convert';
import 'dart:developer' as developer;

import 'github.dart';
import 'graphql.dart';

/// Whether `path` is a Markdown file.
bool isMarkdown(String path) {
  final lower = path.toLowerCase();
  return lower.endsWith('.md') ||
      lower.endsWith('.markdown') ||
      lower.endsWith('.mdx');
}

/// The Markdown files on a repository's default branch.
class DocsTree {
  const DocsTree({required this.branch, required this.paths});

  /// The default branch's name.
  final String branch;

  /// The Markdown files' paths, sorted.
  final List<String> paths;
}

/// The Markdown files on `nameWithOwner`'s default branch; an empty tree
/// for an empty repository.
Future<DocsTree> docsTree(String token, String nameWithOwner) async {
  final (owner, name) = _split(nameWithOwner);
  final data = await query(
    token,
    r'''query($owner: String!, $name: String!) {
  repository(owner: $owner, name: $name) {
    defaultBranchRef { name target { oid } }
  }
}''',
    {'owner': owner, 'name': name},
  );
  final ref = data['repository']?['defaultBranchRef'] as Json?;
  if (ref == null) return const DocsTree(branch: 'main', paths: []);
  final branch = ref['name'] as String;
  final oid = ref['target']['oid'] as String;

  final HttpReply reply;
  try {
    reply = await get(
      'https://api.github.com/repos/$nameWithOwner/git/trees/$oid?recursive=1',
      {
        'Authorization': 'bearer $token',
        'Accept': 'application/vnd.github+json',
      },
    );
  } catch (e) {
    throw OtherError(e.toString());
  }
  if (reply.status == 401) throw const Unauthorized();
  if (!reply.ok) throw OtherError('GitHub: HTTP ${reply.status}');
  final tree = jsonDecode(reply.body) as Json;
  if (tree['truncated'] == true) {
    developer.log('$nameWithOwner: tree truncated', name: 'gitdash');
  }
  final paths = [
    for (final entry in (tree['tree'] as List? ?? const []).whereType<Json>())
      if (entry['type'] == 'blob' && isMarkdown(entry['path'] as String))
        entry['path'] as String,
  ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return DocsTree(branch: branch, paths: paths);
}

/// A doc as read: its text, and the commit `branch` was at when it was read
/// (a commit made from it must follow that one).
class DocFile {
  const DocFile({required this.text, required this.headOid});

  final String text;
  final String headOid;
}

/// Reads `path` on `branch` of `nameWithOwner`.
Future<DocFile> docFile(
  String token,
  String nameWithOwner,
  String branch,
  String path,
) async {
  final (owner, name) = _split(nameWithOwner);
  final data = await query(
    token,
    r'''query($owner: String!, $name: String!, $ref: String!, $file: String!) {
  repository(owner: $owner, name: $name) {
    ref(qualifiedName: $ref) { target { oid } }
    object(expression: $file) { ... on Blob { text isBinary } }
  }
}''',
    {
      'owner': owner,
      'name': name,
      'ref': 'refs/heads/$branch',
      'file': '$branch:$path',
    },
  );
  final repository = data['repository'] as Json?;
  final head = repository?['ref']?['target']?['oid'] as String?;
  final blob = repository?['object'] as Json?;
  if (head == null || blob == null) throw OtherError('$path is gone');
  if (blob['isBinary'] == true) throw OtherError("$path isn't text");
  return DocFile(text: blob['text'] as String? ?? '', headOid: head);
}

/// Commits `text` as `path` on `branch`, after `expectedHeadOid` (GitHub
/// refuses it if the branch has moved on since). Returns the new commit's
/// oid.
Future<String> commitDoc(
  String token, {
  required String nameWithOwner,
  required String branch,
  required String expectedHeadOid,
  required String path,
  required String text,
  required String message,
}) async {
  final data = await query(
    token,
    r'''mutation($input: CreateCommitOnBranchInput!) {
  createCommitOnBranch(input: $input) { commit { oid } }
}''',
    {
      'input': {
        'branch': {
          'repositoryNameWithOwner': nameWithOwner,
          'branchName': branch,
        },
        'message': {'headline': message},
        'expectedHeadOid': expectedHeadOid,
        'fileChanges': {
          'additions': [
            {'path': path, 'contents': base64.encode(utf8.encode(text))},
          ],
        },
      },
    },
  );
  final oid = data['createCommitOnBranch']?['commit']?['oid'] as String?;
  if (oid == null) {
    throw OtherError(
      'GitHub refused the commit. Has $branch changed since the doc was '
      'opened?',
    );
  }
  return oid;
}

(String, String) _split(String nameWithOwner) {
  final i = nameWithOwner.indexOf('/');
  return (nameWithOwner.substring(0, i), nameWithOwner.substring(i + 1));
}
