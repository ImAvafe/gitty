/// The GraphQL calls GitDash makes, with typed results.
library;

import 'dart:developer' as developer;

import 'graphql.dart';

/// The most pages a paginated call reads (100 items each).
const _maxPages = 20;

class Viewer {
  const Viewer({required this.id, required this.login});

  final String id;
  final String login;
}

/// The signed-in user.
Future<Viewer> viewer(String token) async {
  final data = await query(token, 'query { viewer { id login } }');
  final v = data['viewer'] as Json;
  return Viewer(id: v['id'] as String, login: v['login'] as String);
}

/// A repository, as the add-repository picker lists it.
class RepositoryRef {
  const RepositoryRef({
    required this.id,
    required this.nameWithOwner,
    required this.isPrivate,
    required this.ownerId,
    required this.ownerKind,
  });

  factory RepositoryRef.fromJson(Json json) => RepositoryRef(
    id: json['id'] as String,
    nameWithOwner: json['nameWithOwner'] as String,
    isPrivate: json['isPrivate'] as bool? ?? false,
    ownerId: json['owner']['id'] as String,
    ownerKind: json['owner']['__typename'] as String,
  );

  /// Its node id.
  final String id;

  /// `owner/name`.
  final String nameWithOwner;

  /// Only those given access see it.
  final bool isPrivate;

  /// Its owner's node id.
  final String ownerId;

  /// `User` or `Organization`.
  final String ownerKind;
}

/// Every repository the user can reach: their own, those they collaborate
/// on, and their organizations', most recently pushed first.
Future<List<RepositoryRef>> accessibleRepositories(String token) async {
  const q = '''query(\$after: String) {
  viewer {
    repositories(first: 100, after: \$after,
      affiliations: [OWNER, COLLABORATOR, ORGANIZATION_MEMBER],
      ownerAffiliations: [OWNER, COLLABORATOR, ORGANIZATION_MEMBER],
      orderBy: { field: PUSHED_AT, direction: DESC }) {
      nodes { id nameWithOwner isPrivate owner { __typename id } }
      pageInfo { hasNextPage endCursor }
    }
  }
}''';
  final nodes = await _paginate(
    token,
    q,
    {},
    (data) => data['viewer']?['repositories'] as Json?,
  );
  return nodes.map(RepositoryRef.fromJson).toList();
}

/// The name GitHub gives a new repository typed as `typed`: spaces and
/// other characters it doesn't take become `-`. Null when nothing is left.
String? repositoryName(String typed) {
  final name = typed
      .trim()
      .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  if (name.isEmpty || name == '.' || name == '..' || name.length > 100) {
    return null;
  }
  return name;
}

/// Makes a private repository named `name` on the user's own account, with
/// nothing in it.
Future<RepositoryRef> createRepository(String token, String name) async {
  final data = await query(
    token,
    r'''mutation($name: String!) {
  createRepository(input: { name: $name, visibility: PRIVATE }) {
    repository { id nameWithOwner isPrivate owner { __typename id } }
  }
}''',
    {'name': name},
  );
  return RepositoryRef.fromJson(data['createRepository']['repository'] as Json);
}

/// A Project (v2).
class ProjectRef {
  const ProjectRef({
    required this.id,
    required this.title,
    required this.number,
    required this.closed,
  });

  factory ProjectRef.fromJson(Json json) => ProjectRef(
    id: json['id'] as String,
    title: json['title'] as String,
    number: (json['number'] as num).toInt(),
    closed: json['closed'] as bool,
  );

  /// Its node id.
  final String id;
  final String title;
  final int number;
  final bool closed;
}

/// The title of a repository's GitDash Project: `{repo name} - GitDash`.
String gitdashProjectTitle(String nameWithOwner) =>
    '${nameWithOwner.split('/').last} - GitDash';

/// The open Project titled `title` exactly that `owner` (a user's or an
/// organization's node id) has, if there is one.
Future<ProjectRef?> findProject(
  String token,
  String owner,
  String title,
) async {
  const q = r'''query($owner: ID!, $title: String!) {
  node(id: $owner) {
    ... on ProjectV2Owner { projectsV2(first: 20, query: $title) { nodes { id title number closed } } }
  }
}''';
  final data = await query(token, q, {'owner': owner, 'title': title});
  final nodes = (data['node']?['projectsV2']?['nodes'] as List?) ?? const [];
  for (final node in nodes.whereType<Json>()) {
    final project = ProjectRef.fromJson(node);
    if (project.title == title && !project.closed) return project;
  }
  return null;
}

/// Makes a Project titled `title` owned by `owner` (a user's or an
/// organization's node id).
Future<ProjectRef> _createProject(
  String token,
  String owner,
  String title,
) async {
  final data = await query(
    token,
    r'''mutation($owner: ID!, $title: String!) {
  createProjectV2(input: { ownerId: $owner, title: $title }) {
    projectV2 { id title number closed }
  }
}''',
    {'owner': owner, 'title': title},
  );
  return ProjectRef.fromJson(data['createProjectV2']['projectV2'] as Json);
}

/// Makes `repository`'s GitDash Project, or finds the one made before,
/// titled `{repo name} - GitDash`. An organization's repository gets a
/// Project of the organization's (a Project links only to its owner's
/// repositories), or the user's if they may not make one there; anyone
/// else's, the user's. It is linked to the repository when GitHub allows
/// it and has the repository's open issues on it. GitHub gives a new
/// Project its default Status field (Todo, In Progress, Done); GitDash
/// puts Backburner before them.
Future<ProjectRef> ensureGitdashProject(
  String token,
  String viewerId,
  RepositoryRef repository,
) async {
  final title = gitdashProjectTitle(repository.nameWithOwner);
  final organization = repository.ownerKind == 'Organization'
      ? repository.ownerId
      : null;
  for (final owner in [?organization, viewerId]) {
    final found = await findProject(token, owner, title);
    if (found != null) return found;
  }

  ProjectRef project;
  if (organization != null) {
    try {
      project = await _createProject(token, organization, title);
    } on GitHubError catch (error) {
      developer.log(
        "$title: not made in the organization ($error); making it the user's",
        name: 'gitdash',
      );
      project = await _createProject(token, viewerId, title);
    }
  } else {
    project = await _createProject(token, viewerId, title);
  }

  // Shows the Project on the repository's Projects tab; refused when the
  // Project's owner is not the repository's, which is fine.
  try {
    await query(
      token,
      r'''mutation($project: ID!, $repo: ID!) {
  linkProjectV2ToRepository(input: { projectId: $project, repositoryId: $repo }) { clientMutationId }
}''',
      {'project': project.id, 'repo': repository.id},
    );
  } on GitHubError catch (error) {
    developer.log(
      '$title: not linked to ${repository.nameWithOwner}: $error',
      name: 'gitdash',
    );
  }

  // A Project found above was made before, and keeps its columns.
  try {
    await _addBackburner(token, project.id);
  } on GitHubError catch (error) {
    developer.log('$title: no Backburner column: $error', name: 'gitdash');
  }

  for (final issue in await _openIssueIds(token, repository.nameWithOwner)) {
    await addItem(token, project.id, issue);
  }
  return project;
}

/// The Status column GitDash adds before a new Project's own.
const backburner = 'Backburner';

/// Puts a gray Backburner option first in the Project's Status field,
/// keeping its other options (their ids, colors and descriptions) as they
/// are.
Future<void> _addBackburner(String token, String projectId) async {
  final data = await query(
    token,
    r'''query($project: ID!) {
  node(id: $project) {
    ... on ProjectV2 {
      field(name: "Status") {
        ... on ProjectV2SingleSelectField { id options { id name color description } }
      }
    }
  }
}''',
    {'project': projectId},
  );
  final field = data['node']?['field'] as Json?;
  final fieldId = field?['id'] as String?;
  if (field == null || fieldId == null) return;
  final options = [
    for (final option in (field['options'] as List).whereType<Json>())
      {
        'id': option['id'],
        'name': option['name'],
        'color': option['color'],
        'description': option['description'] ?? '',
      },
  ];
  if (options.any((o) => o['name'] == backburner)) return;
  await query(
    token,
    r'''mutation($field: ID!, $options: [ProjectV2SingleSelectFieldOptionInput!]) {
  updateProjectV2Field(input: { fieldId: $field, singleSelectOptions: $options }) {
    clientMutationId
  }
}''',
    {
      'field': fieldId,
      'options': [
        {'name': backburner, 'color': 'GRAY', 'description': ''},
        ...options,
      ],
    },
  );
}

/// A Status option: a board column.
class StatusOption {
  const StatusOption({required this.id, required this.name});

  final String id;
  final String name;
}

/// A Project's board: its Status field (the columns, in order) and its
/// items.
class Board {
  const Board({
    required this.statusField,
    required this.statuses,
    required this.items,
  });

  /// The Status field's node id; null if the Project has none.
  final String? statusField;
  final List<StatusOption> statuses;
  final List<Item> items;
}

/// What a Project item is.
enum ItemKind {
  issue,
  pullRequest,
  draftIssue,
  other;

  static ItemKind parse(String? type) => switch (type) {
    'ISSUE' => issue,
    'PULL_REQUEST' => pullRequest,
    'DRAFT_ISSUE' => draftIssue,
    _ => other,
  };
}

/// An item on a Project: an issue, a pull request or a draft issue.
class Item {
  const Item({
    required this.id,
    required this.kind,
    required this.contentId,
    required this.title,
    required this.status,
    required this.assignees,
    required this.repository,
    required this.url,
  });

  /// The item's node id (not its issue's).
  final String id;
  final ItemKind kind;

  /// Its issue's, pull request's or draft's node id.
  final String contentId;
  final String title;

  /// Its Status option's name; null when it has none.
  final String? status;

  /// Its assignees' logins.
  final List<String> assignees;

  /// The repository of its issue or pull request (`owner/name`); null
  /// for a draft.
  final String? repository;

  /// Its issue or pull request's web page.
  final String? url;
}

/// A Project's board, without sub-issues (they show under their parent,
/// as GitHub has them); null if there is no such Project (deleted).
Future<Board?> projectBoard(String token, String projectId) async {
  const q = r'''query($id: ID!, $after: String) {
  node(id: $id) {
    ... on ProjectV2 {
      field(name: "Status") {
        ... on ProjectV2SingleSelectField { id options { id name } }
      }
      items(first: 100, after: $after) {
        nodes {
          id
          type
          status: fieldValueByName(name: "Status") {
            ... on ProjectV2ItemFieldSingleSelectValue { name }
          }
          content {
            ... on DraftIssue { id title assignees(first: 10) { nodes { login } } }
            ... on Issue { id title url repository { nameWithOwner } assignees(first: 10) { nodes { login } } parent { id } }
            ... on PullRequest { id title url repository { nameWithOwner } assignees(first: 10) { nodes { login } } }
          }
        }
        pageInfo { hasNextPage endCursor }
      }
    }
  }
}''';

  var found = false;
  String? statusField;
  var statuses = <StatusOption>[];
  final nodes = await _paginate(token, q, {'id': projectId}, (data) {
    final project = data['node'] as Json?;
    if (project == null) return null;
    found = true;
    final field = project['field'] as Json?;
    if (statusField == null && field != null) {
      statusField = field['id'] as String?;
      statuses = [
        for (final o in (field['options'] as List? ?? const []))
          StatusOption(id: o['id'] as String, name: o['name'] as String),
      ];
    }
    return project['items'] as Json?;
  });
  if (!found) return null;

  final items = <Item>[];
  for (final node in nodes) {
    // An item whose content the token cannot see (a private repository's
    // issue) has none: leave it out.
    final content = node['content'] as Json?;
    if (content == null) continue;
    // A sub-issue is not a card: it shows under its parent, in the issue
    // modal's Sub-issues (GitHub says which issues are).
    if (content['parent'] != null) continue;
    final contentId = content['id'] as String?;
    if (contentId == null) continue;
    items.add(
      Item(
        id: node['id'] as String,
        kind: ItemKind.parse(node['type'] as String?),
        contentId: contentId,
        title: content['title'] as String? ?? '',
        status: node['status']?['name'] as String?,
        assignees: [
          for (final a in (content['assignees']?['nodes'] as List? ?? const []))
            a['login'] as String,
        ],
        repository: content['repository']?['nameWithOwner'] as String?,
        url: content['url'] as String?,
      ),
    );
  }
  return Board(statusField: statusField, statuses: statuses, items: items);
}

/// A new issue in a repository: its node id and web page.
typedef NewIssue = ({String id, String url});

/// Opens an issue titled `title` in the repository with node id
/// `repositoryId`.
Future<NewIssue> createIssue(
  String token,
  String repositoryId,
  String title,
) async {
  final data = await query(
    token,
    r'''mutation($repo: ID!, $title: String!) {
  createIssue(input: { repositoryId: $repo, title: $title }) { issue { id url } }
}''',
    {'repo': repositoryId, 'title': title},
  );
  final issue = data['createIssue']?['issue'];
  final id = issue?['id'], url = issue?['url'];
  if (id is String && url is String) return (id: id, url: url);
  throw const OtherError('GitHub made no issue');
}

/// Puts an issue or pull request (`contentId`) on a Project: the item's
/// node id.
Future<String> addItem(String token, String projectId, String contentId) async {
  final data = await query(
    token,
    r'''mutation($project: ID!, $content: ID!) {
  addProjectV2ItemById(input: { projectId: $project, contentId: $content }) { item { id } }
}''',
    {'project': projectId, 'content': contentId},
  );
  final id = data['addProjectV2ItemById']?['item']?['id'];
  if (id is String) return id;
  throw const OtherError('GitHub added no item');
}

/// Sets an item's Status to the option `optionId`, or clears it (null).
Future<void> setItemStatus(
  String token,
  String projectId,
  String itemId,
  String fieldId,
  String? optionId,
) async {
  if (optionId != null) {
    await query(
      token,
      r'''mutation($project: ID!, $item: ID!, $field: ID!, $option: String!) {
  updateProjectV2ItemFieldValue(input: {
    projectId: $project, itemId: $item, fieldId: $field,
    value: { singleSelectOptionId: $option }
  }) { clientMutationId }
}''',
      {
        'project': projectId,
        'item': itemId,
        'field': fieldId,
        'option': optionId,
      },
    );
  } else {
    await query(
      token,
      r'''mutation($project: ID!, $item: ID!, $field: ID!) {
  clearProjectV2ItemFieldValue(input: { projectId: $project, itemId: $item, fieldId: $field }) {
    clientMutationId
  }
}''',
      {'project': projectId, 'item': itemId, 'field': fieldId},
    );
  }
}

/// Puts an item right after the item `after` in the Project's order, or
/// first (null).
Future<void> moveItem(
  String token,
  String projectId,
  String itemId,
  String? after,
) async {
  await query(
    token,
    r'''mutation($project: ID!, $item: ID!, $after: ID) {
  updateProjectV2ItemPosition(input: { projectId: $project, itemId: $item, afterId: $after }) {
    clientMutationId
  }
}''',
    {'project': projectId, 'item': itemId, 'after': after},
  );
}

/// Deletes an issue (`contentId`) from GitHub; only the repository's
/// admins and owners may.
Future<void> deleteIssue(String token, String contentId) async {
  await query(
    token,
    r'mutation($id: ID!) { deleteIssue(input: { issueId: $id }) { clientMutationId } }',
    {'id': contentId},
  );
}

/// Takes an item off a Project (a draft issue is deleted with it).
Future<void> deleteItem(String token, String projectId, String itemId) async {
  await query(
    token,
    r'''mutation($project: ID!, $item: ID!) {
  deleteProjectV2Item(input: { projectId: $project, itemId: $item }) { deletedItemId }
}''',
    {'project': projectId, 'item': itemId},
  );
}

/// Renames an issue, pull request or draft issue (`contentId`).
Future<void> renameItem(
  String token,
  ItemKind kind,
  String contentId,
  String title,
) async {
  final mutation = switch (kind) {
    ItemKind.issue => r'mutation($id: ID!, $title: String!) { updateIssue(input: { id: $id, title: $title }) { clientMutationId } }',
    ItemKind.pullRequest => r'mutation($id: ID!, $title: String!) { updatePullRequest(input: { pullRequestId: $id, title: $title }) { clientMutationId } }',
    ItemKind.draftIssue => r'mutation($id: ID!, $title: String!) { updateProjectV2DraftIssue(input: { draftIssueId: $id, title: $title }) { clientMutationId } }',
    ItemKind.other => throw const OtherError('this item cannot be renamed'),
  };
  await query(token, mutation, {'id': contentId, 'title': title});
}

/// The node ids of a repository's open issues.
Future<List<String>> _openIssueIds(String token, String nameWithOwner) async {
  const q = r'''query($owner: String!, $name: String!, $after: String) {
  repository(owner: $owner, name: $name) {
    issues(first: 100, after: $after, states: OPEN) {
      nodes { id }
      pageInfo { hasNextPage endCursor }
    }
  }
}''';
  final (owner, name) = split(nameWithOwner);
  final nodes = await _paginate(token, q, {
    'owner': owner,
    'name': name,
  }, (data) => data['repository']?['issues'] as Json?);
  return [for (final n in nodes) n['id'] as String];
}

/// `owner/name` as its two parts.
(String, String) split(String nameWithOwner) {
  final slash = nameWithOwner.indexOf('/');
  if (slash < 0) throw OtherError('not owner/name: $nameWithOwner');
  return (
    nameWithOwner.substring(0, slash),
    nameWithOwner.substring(slash + 1),
  );
}

/// Reads every page of a connection: `connection` finds it in a page's
/// data (`{ nodes, pageInfo }`); `$after` is the cursor.
Future<List<Json>> _paginate(
  String token,
  String queryText,
  Json variables,
  Json? Function(Json data) connection,
) async {
  final all = <Json>[];
  final vars = {...variables};
  for (var i = 0; i < _maxPages; i++) {
    final data = await query(token, queryText, vars);
    final page = connection(data);
    if (page == null) break;
    all.addAll(((page['nodes'] as List?) ?? const []).whereType<Json>());
    final info = page['pageInfo'] as Json?;
    if (info?['hasNextPage'] != true) break;
    vars['after'] = info!['endCursor'];
  }
  return all;
}
