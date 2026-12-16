/// The GraphQL calls of the issue modal: an issue's details (description,
/// assignees, sub-issues, comments) and the changes it makes to them.
library;

import 'api.dart';
import 'graphql.dart';

/// A GitHub user, as the modal shows one.
class Person {
  const Person({
    required this.id,
    required this.login,
    required this.avatarUrl,
  });

  factory Person.fromJson(Json json) => Person(
    id: json['id'] as String? ?? '',
    login: json['login'] as String,
    avatarUrl: json['avatarUrl'] as String,
  );

  /// Its node id; empty for an author (who is never assigned from here).
  final String id;
  final String login;
  final String avatarUrl;
}

/// A repository's node id and `owner/name`.
class RepositoryName {
  const RepositoryName({required this.id, required this.nameWithOwner});

  final String id;
  final String nameWithOwner;
}

class SubIssue {
  const SubIssue({
    required this.id,
    required this.title,
    required this.url,
    required this.state,
    required this.repository,
    this.assignees = const [],
  });

  factory SubIssue.fromJson(Json json) => SubIssue(
    id: json['id'] as String,
    title: json['title'] as String,
    url: json['url'] as String,
    state: json['state'] as String,
    repository: RepositoryName(
      id: json['repository']['id'] as String,
      nameWithOwner: json['repository']['nameWithOwner'] as String,
    ),
    assignees: [
      for (final a in _nodes(json['assignees'], Person.fromJson)) a.login,
    ],
  );

  final String id;
  final String title;
  final String url;

  /// `OPEN` or `CLOSED`.
  final String state;

  /// The repository it is in (a sub-issue can be in another one).
  final RepositoryName repository;

  /// Who is assigned, by login.
  final List<String> assignees;

  bool get closed => state == 'CLOSED';

  SubIssue copyWith({String? title, String? state, List<String>? assignees}) =>
      SubIssue(
        id: id,
        title: title ?? this.title,
        url: url,
        state: state ?? this.state,
        repository: repository,
        assignees: assignees ?? this.assignees,
      );
}

/// `subs` as the Sub-issues section lists them: the open ones, then the
/// closed (Done) ones, each in GitHub's order.
List<SubIssue> openFirst(List<SubIssue> subs) => [
  ...subs.where((s) => !s.closed),
  ...subs.where((s) => s.closed),
];

class Comment {
  const Comment({
    required this.id,
    required this.body,
    required this.createdAt,
    required this.author,
    required this.viewerCanUpdate,
    required this.viewerCanDelete,
  });

  factory Comment.fromJson(Json json) => Comment(
    id: json['id'] as String,
    body: json['body'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
    author: json['author'] == null
        ? null
        : Person.fromJson(json['author'] as Json),
    viewerCanUpdate: json['viewerCanUpdate'] as bool? ?? false,
    viewerCanDelete: json['viewerCanDelete'] as bool? ?? false,
  );

  final String id;
  final String body;

  /// ISO 8601.
  final String createdAt;

  /// Null for a deleted account ("ghost").
  final Person? author;
  final bool viewerCanUpdate;
  final bool viewerCanDelete;

  Comment withBody(String body) => Comment(
    id: id,
    body: body,
    createdAt: createdAt,
    author: author,
    viewerCanUpdate: viewerCanUpdate,
    viewerCanDelete: viewerCanDelete,
  );
}

/// What the modal shows of an issue besides its title and Status (which the
/// board has).
class Details {
  const Details({
    this.number,
    this.body = '',
    this.author,
    this.createdAt = '',
    this.viewerCanUpdate = false,
    this.assignees = const [],
    this.subIssues = const [],
    this.hasSubIssues = false,
    this.comments = const [],
    this.hasComments = false,
  });

  /// Null for a draft.
  final int? number;
  final String body;
  final Person? author;

  /// ISO 8601.
  final String createdAt;

  /// Whether the user may edit its title, description and assignees.
  final bool viewerCanUpdate;
  final List<Person> assignees;

  /// An issue's; pull requests and drafts have none.
  final List<SubIssue> subIssues;

  /// Whether it can have sub-issues (an issue).
  final bool hasSubIssues;

  /// Drafts have none.
  final List<Comment> comments;
  final bool hasComments;

  Details copyWith({
    String? body,
    List<Person>? assignees,
    List<SubIssue>? subIssues,
    List<Comment>? comments,
  }) => Details(
    number: number,
    body: body ?? this.body,
    author: author,
    createdAt: createdAt,
    viewerCanUpdate: viewerCanUpdate,
    assignees: assignees ?? this.assignees,
    subIssues: subIssues ?? this.subIssues,
    hasSubIssues: hasSubIssues,
    comments: comments ?? this.comments,
    hasComments: hasComments,
  );
}

const _person = 'login avatarUrl';
const _comment =
    'id body createdAt viewerCanUpdate viewerCanDelete author { login avatarUrl }';

List<T> _nodes<T>(dynamic connection, T Function(Json) parse) => [
  for (final n
      in ((connection?['nodes'] as List?) ?? const []).whereType<Json>())
    parse(n),
];

/// An issue's, pull request's or draft's (`contentId`) details.
Future<Details> details(String token, String contentId) async {
  final q =
      '''query(\$id: ID!) {
  node(id: \$id) {
    __typename
    ... on Issue {
      number body createdAt viewerCanUpdate
      author { $_person }
      assignees(first: 20) { nodes { id $_person } }
      subIssues(first: 50) { nodes { id title url state repository { id nameWithOwner } assignees(first: 20) { nodes { id login } } } }
      comments(first: 100) { nodes { $_comment } }
    }
    ... on PullRequest {
      number body createdAt viewerCanUpdate
      author { $_person }
      assignees(first: 20) { nodes { id $_person } }
      comments(first: 100) { nodes { $_comment } }
    }
    ... on DraftIssue {
      body createdAt
      author: creator { $_person }
      assignees(first: 20) { nodes { id $_person } }
    }
  }
}''';
  final data = await query(token, q, {'id': contentId});
  final node = data['node'] as Json?;
  if (node == null) throw const OtherError('GitHub has no such issue');
  return Details(
    number: (node['number'] as num?)?.toInt(),
    body: node['body'] as String? ?? '',
    author: node['author'] == null
        ? null
        : Person.fromJson(node['author'] as Json),
    createdAt: node['createdAt'] as String? ?? '',
    // A draft is the Project's: whoever can open it can edit it.
    viewerCanUpdate:
        node['viewerCanUpdate'] as bool? ?? node['__typename'] == 'DraftIssue',
    assignees: _nodes(node['assignees'], Person.fromJson),
    hasSubIssues: node['subIssues'] != null,
    subIssues: _nodes(node['subIssues'], SubIssue.fromJson),
    hasComments: node['comments'] != null,
    comments: _nodes(node['comments'], Comment.fromJson),
  );
}

/// The people who can be assigned to the repository's (`repositoryId`)
/// issues.
Future<List<Person>> assignableUsers(String token, String repositoryId) async {
  final data = await query(
    token,
    'query(\$id: ID!) { node(id: \$id) { ... on Repository { assignableUsers(first: 100) { nodes { id $_person } } } } }',
    {'id': repositoryId},
  );
  return _nodes(data['node']?['assignableUsers'], Person.fromJson);
}

/// Replaces an issue's, pull request's or draft's description.
Future<void> setBody(
  String token,
  ItemKind kind,
  String contentId,
  String body,
) async {
  final mutation = switch (kind) {
    ItemKind.issue => r'mutation($id: ID!, $body: String!) { updateIssue(input: { id: $id, body: $body }) { clientMutationId } }',
    ItemKind.pullRequest => r'mutation($id: ID!, $body: String!) { updatePullRequest(input: { pullRequestId: $id, body: $body }) { clientMutationId } }',
    ItemKind.draftIssue => r'mutation($id: ID!, $body: String!) { updateProjectV2DraftIssue(input: { draftIssueId: $id, body: $body }) { clientMutationId } }',
    ItemKind.other => throw const OtherError('this item cannot be edited'),
  };
  await query(token, mutation, {'id': contentId, 'body': body});
}

/// Sets who is assigned: `all` is everyone it should have, `added` and
/// `removed` the change (an issue or pull request takes the change, a draft
/// the whole list).
Future<void> setAssignees(
  String token,
  ItemKind kind,
  String contentId, {
  required List<String> all,
  required List<String> added,
  required List<String> removed,
}) async {
  if (kind == ItemKind.draftIssue) {
    await query(
      token,
      r'mutation($id: ID!, $ids: [ID!]) { updateProjectV2DraftIssue(input: { draftIssueId: $id, assigneeIds: $ids }) { clientMutationId } }',
      {'id': contentId, 'ids': all},
    );
    return;
  }
  if (added.isNotEmpty) {
    await query(
      token,
      r'mutation($id: ID!, $ids: [ID!]!) { addAssigneesToAssignable(input: { assignableId: $id, assigneeIds: $ids }) { clientMutationId } }',
      {'id': contentId, 'ids': added},
    );
  }
  if (removed.isNotEmpty) {
    await query(
      token,
      r'mutation($id: ID!, $ids: [ID!]!) { removeAssigneesFromAssignable(input: { assignableId: $id, assigneeIds: $ids }) { clientMutationId } }',
      {'id': contentId, 'ids': removed},
    );
  }
}

/// Comments on an issue or pull request (`subjectId`), giving the comment
/// back.
Future<Comment> addComment(String token, String subjectId, String body) async {
  final data = await query(
    token,
    'mutation(\$id: ID!, \$body: String!) { addComment(input: { subjectId: \$id, body: \$body }) { commentEdge { node { $_comment } } } }',
    {'id': subjectId, 'body': body},
  );
  final node = data['addComment']?['commentEdge']?['node'];
  if (node is! Json) {
    throw const OtherError("GitHub's answer was not understood");
  }
  return Comment.fromJson(node);
}

Future<void> editComment(String token, String commentId, String body) async {
  await query(
    token,
    r'mutation($id: ID!, $body: String!) { updateIssueComment(input: { id: $id, body: $body }) { clientMutationId } }',
    {'id': commentId, 'body': body},
  );
}

Future<void> deleteComment(String token, String commentId) async {
  await query(
    token,
    r'mutation($id: ID!) { deleteIssueComment(input: { id: $id }) { clientMutationId } }',
    {'id': commentId},
  );
}

/// Closes an issue (`closed`) or reopens it.
Future<void> setClosed(String token, String issueId, bool closed) async {
  await query(
    token,
    closed
        ? r'mutation($id: ID!) { closeIssue(input: { issueId: $id }) { clientMutationId } }'
        : r'mutation($id: ID!) { reopenIssue(input: { issueId: $id }) { clientMutationId } }',
    {'id': issueId},
  );
}

/// Makes the issue `childId` a sub-issue of `parentId`.
Future<void> addSubIssue(String token, String parentId, String childId) async {
  await query(
    token,
    r'mutation($parent: ID!, $child: ID!) { addSubIssue(input: { issueId: $parent, subIssueId: $child }) { clientMutationId } }',
    {'parent': parentId, 'child': childId},
  );
}

/// Moves the sub-issue `childId` of `parentId` after `afterId`, or before
/// `beforeId` (to the top of its list).
Future<void> reprioritizeSubIssue(
  String token,
  String parentId,
  String childId, {
  String? afterId,
  String? beforeId,
}) async {
  await query(
    token,
    r'mutation($parent: ID!, $child: ID!, $after: ID, $before: ID) { reprioritizeSubIssue(input: { issueId: $parent, subIssueId: $child, afterId: $after, beforeId: $before }) { clientMutationId } }',
    {
      'parent': parentId,
      'child': childId,
      'after': afterId,
      'before': beforeId,
    },
  );
}
