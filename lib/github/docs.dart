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
  const DocsTree({
    required this.branch,
    required this.paths,
    this.others = const [],
    this.truncated = false,
  });

  /// The default branch's name.
  final String branch;

  /// The Markdown files' paths, sorted.
  final List<String> paths;

  /// The other files' paths.
  final List<String> others;

  /// Whether GitHub left files out, the repository having too many.
  final bool truncated;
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
  final files = [
    for (final entry in (tree['tree'] as List? ?? const []).whereType<Json>())
      if (entry['type'] == 'blob') entry['path'] as String,
  ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return DocsTree(
    branch: branch,
    paths: [...files.where(isMarkdown)],
    others: [...files.where((f) => !isMarkdown(f))],
    truncated: tree['truncated'] == true,
  );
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

/// The commit `branch` of `nameWithOwner` is at.
Future<String> branchHead(
  String token,
  String nameWithOwner,
  String branch,
) async {
  final (owner, name) = _split(nameWithOwner);
  final data = await query(
    token,
    r'''query($owner: String!, $name: String!, $ref: String!) {
  repository(owner: $owner, name: $name) {
    ref(qualifiedName: $ref) { target { oid } }
  }
}''',
    {'owner': owner, 'name': name, 'ref': 'refs/heads/$branch'},
  );
  final head = data['repository']?['ref']?['target']?['oid'] as String?;
  if (head == null) throw OtherError('$branch is gone');
  return head;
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
}) => commitFiles(
  token,
  nameWithOwner: nameWithOwner,
  branch: branch,
  expectedHeadOid: expectedHeadOid,
  additions: {path: text},
  message: message,
);

/// Commits `additions` (each path's text) and `deletions` in one commit, as
/// [commitDoc] does.
Future<String> commitFiles(
  String token, {
  required String nameWithOwner,
  required String branch,
  required String expectedHeadOid,
  required String message,
  Map<String, String> additions = const {},
  List<String> deletions = const [],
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
            for (final MapEntry(key: path, value: text) in additions.entries)
              {'path': path, 'contents': base64.encode(utf8.encode(text))},
          ],
          'deletions': [
            for (final path in deletions) {'path': path},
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
