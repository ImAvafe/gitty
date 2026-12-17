/// The GraphQL calls Gitty makes, with typed results.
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

/// What the app, as GitDash, titled a repository's Project before Projects
/// were marked (`{repo name} - GitDash`): how one of those is found, to
/// mark it.
String _unmarkedTitle(String nameWithOwner) =>
    '${nameWithOwner.split('/').last} - GitDash';

/// What a Gitty Project's short description starts with, before its
/// repository's `owner/name`: what makes a Project a Gitty board, and for
/// which repository, whatever it is titled.
const _marker = 'Gitty board for ';

/// [_marker] from when the app was called GitDash. A Project marked with it
/// is still a board, and is marked again with [_marker] when it is found
/// ([_gittyProject]).
const _legacyMarker = 'GitDash board for ';

/// The short description that marks a Project as `nameWithOwner`'s board.
String gittyDescription(String nameWithOwner) => '$_marker$nameWithOwner';

/// The repository (`owner/name`) a Project with `description` is the
/// Gitty board of (marked as one by Gitty or GitDash), or null if it is not
/// one.
String? markedRepository(String? description) {
  if (description == null) return null;
  final marker = description.startsWith(_marker)
      ? _marker
      : description.startsWith(_legacyMarker)
      ? _legacyMarker
      : null;
  if (marker == null) return null;
  final name = description
      .substring(marker.length)
      .trim()
      .split(RegExp(r'\s'))[0];
  return RegExp(r'^[\w.-]+/[\w.-]+$').hasMatch(name) ? name : null;
}

/// A Gitty Project: a Project marked as a repository's board.
class GittyProject {
  const GittyProject({
    required this.id,
    required this.title,
    required this.closed,
    required this.nameWithOwner,
    required this.repositoryId,
  });

  /// Its node id.
  final String id;
  final String title;

  /// A closed one is a board removed from Gitty.
  final bool closed;

  /// Its repository, `owner/name`.
  final String nameWithOwner;

  /// Its repository's node id; null if the token cannot see it.
  final String? repositoryId;
}

/// The Gitty Projects `owner` (a user's or an organization's node id)
/// has, open and closed.
Future<List<GittyProject>> _ownerProjects(String token, String owner) async {
  const q = r'''query($owner: ID!, $after: String) {
  node(id: $owner) {
    ... on ProjectV2Owner {
      projectsV2(first: 100, after: $after) {
        nodes {
          id title closed shortDescription
          repositories(first: 20) { nodes { id nameWithOwner } }
        }
        pageInfo { hasNextPage endCursor }
      }
    }
  }
}''';
  final nodes = await _paginate(token, q, {
    'owner': owner,
  }, (data) => data['node']?['projectsV2'] as Json?);
  return [for (final node in nodes) ?await _gittyProject(token, node)];
}

/// The Gitty Project `node` is, or null if it is not one. One still marked
/// as a GitDash board is marked as a Gitty one now (the rest of its short
/// description kept); if GitHub refuses, it stays a board all the same.
Future<GittyProject?> _gittyProject(String token, Json node) async {
  final description = node['shortDescription'] as String?;
  final repository = markedRepository(description);
  if (repository == null) return null;
  if (description != null && description.startsWith(_legacyMarker)) {
    try {
      await updateProject(
        token,
        node['id'] as String,
        shortDescription: _marker + description.substring(_legacyMarker.length),
      );
    } on GitHubError catch (error) {
      developer.log('$repository: not marked as Gitty: $error', name: 'gitty');
    }
  }
  // Its repository is linked to it when they have the same owner; else it
  // is looked up.
  final linked = [
    for (final r in (node['repositories']?['nodes'] as List? ?? const []))
      if (r is Json && r['nameWithOwner'] == repository) r['id'] as String,
  ];
  return GittyProject(
    id: node['id'] as String,
    title: node['title'] as String,
    closed: node['closed'] as bool? ?? false,
    nameWithOwner: repository,
    repositoryId: linked.firstOrNull ?? await _repositoryId(token, repository),
  );
}

/// The node id of the repository `nameWithOwner`, if the token can see it.
Future<String?> _repositoryId(String token, String nameWithOwner) async {
  final [owner, name] = nameWithOwner.split('/');
  try {
    final data = await query(
      token,
      r'query($owner: String!, $name: String!) { repository(owner: $owner, name: $name) { id } }',
      {'owner': owner, 'name': name},
    );
    return data['repository']?['id'] as String?;
  } on OtherError catch (error) {
    developer.log('$nameWithOwner: not found: $error', name: 'gitty');
    return null;
  }
}

/// The node ids of the user's organizations.
Future<List<String>> _organizations(String token) async {
  const q = r'''query($after: String) {
  viewer {
    organizations(first: 100, after: $after) {
      nodes { id }
      pageInfo { hasNextPage endCursor }
    }
  }
}''';
  final nodes = await _paginate(
    token,
    q,
    {},
    (data) => data['viewer']?['organizations'] as Json?,
  );
  return [for (final node in nodes) node['id'] as String];
}

/// The boards added to Gitty: the open Gitty Projects of the user
/// (`viewerId`) and of their organizations, one per repository (the first
/// found). Those whose repository the token cannot see are left out.
Future<List<GittyProject>> gittyProjects(String token, String viewerId) async {
  final found = <String, GittyProject>{};
  for (final owner in [viewerId, ...await _organizations(token)]) {
    for (final project in await _ownerProjects(token, owner)) {
      if (project.closed || project.repositoryId == null) continue;
      found.putIfAbsent(project.nameWithOwner, () => project);
    }
  }
  return found.values.toList();
}

/// Changes a Project's title, short description, or whether it is closed.
Future<void> updateProject(
  String token,
  String projectId, {
  String? title,
  String? shortDescription,
  bool? closed,
}) async {
  await query(
    token,
    r'''mutation($input: UpdateProjectV2Input!) {
  updateProjectV2(input: $input) { projectV2 { id } }
}''',
    {
      'input': {
        'projectId': projectId,
        'title': ?title,
        'shortDescription': ?shortDescription,
        'closed': ?closed,
      },
    },
  );
}

/// The open, unmarked Project titled `title` exactly that `owner` (a
/// user's or an organization's node id) has, if there is one.
Future<ProjectRef?> findProject(
  String token,
  String owner,
  String title,
) async {
  const q = r'''query($owner: ID!, $title: String!) {
  node(id: $owner) {
    ... on ProjectV2Owner { projectsV2(first: 20, query: $title) { nodes { id title number closed shortDescription } } }
  }
}''';
  final data = await query(token, q, {'owner': owner, 'title': title});
  final nodes = (data['node']?['projectsV2']?['nodes'] as List?) ?? const [];
  for (final node in nodes.whereType<Json>()) {
    // One marked as a board is another repository's.
    if (markedRepository(node['shortDescription'] as String?) != null) {
      continue;
    }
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

/// Makes `repository`'s Gitty Project, or finds the one made before: one
/// marked as its board (reopened if it was closed, when the board was
/// removed), else an unmarked one titled `{repo name} - Gitty` (made
/// before Projects were marked), which is marked now and titled with the
/// repository's name. An organization's repository gets a Project of the
/// organization's (a Project links only to its owner's repositories), or
/// the user's if they may not make one there; anyone else's, the user's. A
/// new one is titled with the repository's name, marked, linked to the repository when GitHub allows it, and has the
/// repository's open issues on it. GitHub gives a new Project its default
/// Status field (Todo, In Progress, Done); Gitty puts Backburner before
/// them.
Future<GittyProject> ensureGittyProject(
  String token,
  String viewerId,
  RepositoryRef repository,
) async {
  final name = repository.nameWithOwner;
  final organization = repository.ownerKind == 'Organization'
      ? repository.ownerId
      : null;
  final owners = [?organization, viewerId];
  GittyProject made(String id, String title) => GittyProject(
    id: id,
    title: title,
    closed: false,
    nameWithOwner: name,
    repositoryId: repository.id,
  );

  // Marked ones, open ones first.
  final marked = [
    for (final owner in owners)
      for (final project in await _ownerProjects(token, owner))
        if (project.nameWithOwner == name) project,
  ]..sort((a, b) => (a.closed ? 1 : 0) - (b.closed ? 1 : 0));
  if (marked.firstOrNull case final project?) {
    if (project.closed) await updateProject(token, project.id, closed: false);
    return made(project.id, project.title);
  }

  final title = name.split('/').last;
  for (final owner in owners) {
    final found = await findProject(token, owner, _unmarkedTitle(name));
    if (found == null) continue;
    await updateProject(
      token,
      found.id,
      title: title,
      shortDescription: gittyDescription(name),
    );
    return made(found.id, title);
  }

  ProjectRef project;
  if (organization != null) {
    try {
      project = await _createProject(token, organization, title);
    } on GitHubError catch (error) {
      developer.log(
        "$title: not made in the organization ($error); making it the user's",
        name: 'gitty',
      );
      project = await _createProject(token, viewerId, title);
    }
  } else {
    project = await _createProject(token, viewerId, title);
  }
  await updateProject(
    token,
    project.id,
    shortDescription: gittyDescription(name),
  );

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
    developer.log('$title: not linked to $name: $error', name: 'gitty');
  }

  try {
    await _addBackburner(token, project.id);
  } on GitHubError catch (error) {
    developer.log('$title: no Backburner column: $error', name: 'gitty');
  }

  for (final issue in await _openIssueIds(token, name)) {
    await addItem(token, project.id, issue);
  }
  return made(project.id, project.title);
}

/// The short description that marks a Project as the user's Gitty Inbox.
const inboxDescription = 'Gitty inbox';

/// [inboxDescription] from when the app was called GitDash.
const _legacyInboxDescription = 'GitDash inbox';

/// The user's Inbox Project: theirs (`viewerId`), linked to no repository,
/// marked by [inboxDescription] (reopened if it was closed; one marked by
/// GitDash's is marked by Gitty's now). Made if there is none, titled
/// Inbox. Its drafts are open or done: its Status options are made Todo and
/// Done ([_openOrDone]).
Future<String> ensureInbox(String token, String viewerId) async {
  const q = r'''query($owner: ID!, $after: String) {
  node(id: $owner) {
    ... on ProjectV2Owner {
      projectsV2(first: 100, after: $after) {
        nodes { id closed shortDescription }
        pageInfo { hasNextPage endCursor }
      }
    }
  }
}''';
  final nodes = await _paginate(token, q, {
    'owner': viewerId,
  }, (data) => data['node']?['projectsV2'] as Json?);
  String? description(Json node) =>
      (node['shortDescription'] as String?)?.trim();
  // Open ones first, then Gitty's before GitDash's.
  int rank(Json node) =>
      (node['closed'] == true ? 2 : 0) +
      (description(node) == inboxDescription ? 0 : 1);
  final inboxes = [
    for (final node in nodes)
      if (description(node) case inboxDescription || _legacyInboxDescription)
        node,
  ]..sort((a, b) => rank(a) - rank(b));
  final String id;
  if (inboxes.firstOrNull case final inbox?) {
    id = inbox['id'] as String;
    if (inbox['closed'] == true) await updateProject(token, id, closed: false);
    if (description(inbox) != inboxDescription) {
      try {
        await updateProject(token, id, shortDescription: inboxDescription);
      } on GitHubError catch (error) {
        developer.log('Inbox: not marked as Gitty: $error', name: 'gitty');
      }
    }
  } else {
    id = (await _createProject(token, viewerId, 'Inbox')).id;
    await updateProject(token, id, shortDescription: inboxDescription);
  }
  try {
    await _openOrDone(token, id);
  } on GitHubError catch (error) {
    developer.log(
      'Inbox: Status not set to Todo and Done: $error',
      name: 'gitty',
    );
  }
  return id;
}

/// A new draft issue on a Project: its item's node id, the draft's, and
/// its web page ([draftUrl]).
typedef NewDraft = ({String itemId, String draftId, String? url});

/// A draft's web page: its item, open in its Project's side panel
/// (`projectUrl`); null without the item's database id.
String? draftUrl(String? projectUrl, int? itemDatabaseId) =>
    projectUrl == null || itemDatabaseId == null
    ? null
    : '$projectUrl?pane=issue&itemId=$itemDatabaseId';

/// Puts a draft issue titled `title` on a Project.
Future<NewDraft> addDraftIssue(
  String token,
  String projectId,
  String title, {
  String body = '',
  List<String> assigneeIds = const [],
}) async {
  final data = await query(
    token,
    r'''mutation($project: ID!, $title: String!, $body: String, $assignees: [ID!]) {
  addProjectV2DraftIssue(input: { projectId: $project, title: $title, body: $body, assigneeIds: $assignees }) {
    projectItem { id databaseId project { url } content { ... on DraftIssue { id } } }
  }
}''',
    {
      'project': projectId,
      'title': title,
      'body': body,
      'assignees': assigneeIds,
    },
  );
  final item = data['addProjectV2DraftIssue']?['projectItem'];
  final itemId = item?['id'], draftId = item?['content']?['id'];
  if (itemId is String && draftId is String) {
    final url = draftUrl(
      item['project']?['url'] as String?,
      (item['databaseId'] as num?)?.toInt(),
    );
    return (itemId: itemId, draftId: draftId, url: url);
  }
  throw const OtherError('GitHub made no draft');
}

/// Turns a draft item (`itemId`) into an issue in the repository with node
/// id `repositoryId`, keeping its title, description and assignees. The
/// item stays on its Project, now the issue's. Returns the issue's node id.
Future<String> convertDraft(
  String token,
  String itemId,
  String repositoryId,
) async {
  final data = await query(
    token,
    r'''mutation($item: ID!, $repo: ID!) {
  convertProjectV2DraftIssueItemToIssue(input: { itemId: $item, repositoryId: $repo }) {
    item { content { ... on Issue { id } } }
  }
}''',
    {'item': itemId, 'repo': repositoryId},
  );
  final id =
      data['convertProjectV2DraftIssueItemToIssue']?['item']?['content']?['id'];
  if (id is String) return id;
  throw const OtherError('GitHub made no issue');
}

/// The Status column Gitty adds before a new Project's own.
const backburner = 'Backburner';

/// A Project's Status field: its node id and its options (each with its
/// id, name, color and description, as an option input takes them); null
/// if it has none.
Future<(String, List<Json>)?> _statusField(
  String token,
  String projectId,
) async {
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
  if (field == null || fieldId == null) return null;
  return (
    fieldId,
    [
      for (final option in (field['options'] as List).whereType<Json>())
        <String, dynamic>{
          'id': option['id'],
          'name': option['name'],
          'color': option['color'],
          'description': option['description'] ?? '',
        },
    ],
  );
}

/// Replaces the options of a Project's Status field (`fieldId`).
Future<void> _setStatusOptions(
  String token,
  String fieldId,
  List<Json> options,
) async {
  await query(
    token,
    r'''mutation($field: ID!, $options: [ProjectV2SingleSelectFieldOptionInput!]) {
  updateProjectV2Field(input: { fieldId: $field, singleSelectOptions: $options }) {
    clientMutationId
  }
}''',
    {'field': fieldId, 'options': options},
  );
}

/// Puts a gray Backburner option first in the Project's Status field,
/// keeping its other options (their ids, colors and descriptions) as they
/// are.
Future<void> _addBackburner(String token, String projectId) async {
  final status = await _statusField(token, projectId);
  if (status == null) return;
  final (fieldId, options) = status;
  if (options.any((o) => o['name'] == backburner)) return;
  await _setStatusOptions(token, fieldId, [
    {'name': backburner, 'color': 'GRAY', 'description': ''},
    ...options,
  ]);
}

/// Makes a Project's Status options Todo and Done only, keeping those two
/// as they are if it has them. Its items with another Status are left with
/// none: still open.
Future<void> _openOrDone(String token, String projectId) async {
  final status = await _statusField(token, projectId);
  if (status == null) return;
  final (fieldId, options) = status;
  Json? named(String name) => options
      .where((o) => (o['name'] as String).toLowerCase() == name.toLowerCase())
      .firstOrNull;
  final todo = named('Todo'), done = named('Done');
  if (options.length == 2 && todo != null && done != null) return;
  await _setStatusOptions(token, fieldId, [
    todo ?? {'name': 'Todo', 'color': 'GREEN', 'description': ''},
    done ?? {'name': 'Done', 'color': 'PURPLE', 'description': ''},
  ]);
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

  /// Its web page: its issue's or pull request's, or a draft's
  /// ([draftUrl]).
  final String? url;
}

/// What is read of a Project item.
const _itemFields = r'''
          id
          databaseId
          type
          status: fieldValueByName(name: "Status") {
            ... on ProjectV2ItemFieldSingleSelectValue { name }
          }
          content {
            ... on DraftIssue { id title assignees(first: 10) { nodes { login } } }
            ... on Issue { id title url repository { nameWithOwner } assignees(first: 10) { nodes { login } } parent { id } }
            ... on PullRequest { id title url repository { nameWithOwner } assignees(first: 10) { nodes { login } } }
          }
''';

/// The item of `node`, on the Project at `projectUrl`; null for one not
/// shown as a card.
Item? _item(Json node, String? projectUrl) {
  // An item whose content the token cannot see (a private repository's
  // issue) has none: leave it out.
  final content = node['content'] as Json?;
  if (content == null) return null;
  // A sub-issue is not a card: it shows under its parent, in the issue
  // modal's Sub-issues (GitHub says which issues are).
  if (content['parent'] != null) return null;
  final contentId = content['id'] as String?;
  if (contentId == null) return null;
  return Item(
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
    url:
        content['url'] as String? ??
        draftUrl(projectUrl, (node['databaseId'] as num?)?.toInt()),
  );
}

/// The items of each of `projectIds` that GitHub's Project filter finds for
/// `text`, in one request; by Project id.
Future<Map<String, List<Item>>> searchItems(
  String token,
  List<String> projectIds,
  String text,
) async {
  if (projectIds.isEmpty) return const {};
  final ids = [for (var i = 0; i < projectIds.length; i++) i];
  final data = await query(
    token,
    '''query(\$q: String!, ${ids.map((i) => '\$p$i: ID!').join(', ')}) {
${ids.map((i) => '  p$i: node(id: \$p$i) { ... on ProjectV2 { url items(first: 20, query: \$q) { nodes { $_itemFields } } } }').join('\n')}
}''',
    {'q': text, for (final i in ids) 'p$i': projectIds[i]},
  );
  return {
    for (final i in ids)
      projectIds[i]: [
        for (final node in (data['p$i']?['items']?['nodes'] as List? ?? []))
          ?_item(node as Json, data['p$i']?['url'] as String?),
      ],
  };
}

/// A Project's board, without sub-issues (they show under their parent,
/// as GitHub has them); null if there is no such Project (deleted).
Future<Board?> projectBoard(String token, String projectId) async {
  const q =
      '''query(\$id: ID!, \$after: String) {
  node(id: \$id) {
    ... on ProjectV2 {
      url
      field(name: "Status") {
        ... on ProjectV2SingleSelectField { id options { id name } }
      }
      items(first: 100, after: \$after) {
        nodes { $_itemFields }
        pageInfo { hasNextPage endCursor }
      }
    }
  }
}''';

  var found = false;
  String? projectUrl;
  String? statusField;
  var statuses = <StatusOption>[];
  final nodes = await _paginate(token, q, {'id': projectId}, (data) {
    final project = data['node'] as Json?;
    if (project == null) return null;
    found = true;
    projectUrl ??= project['url'] as String?;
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

  final items = [for (final node in nodes) ?_item(node, projectUrl)];
  return Board(statusField: statusField, statuses: statuses, items: items);
}

/// A new issue in a repository: its node id and web page.
typedef NewIssue = ({String id, String url});

/// Opens an issue titled `title` in the repository with node id
/// `repositoryId`.
Future<NewIssue> createIssue(
  String token,
  String repositoryId,
  String title, {
  String body = '',
  List<String> assigneeIds = const [],
}) async {
  final data = await query(
    token,
    r'''mutation($repo: ID!, $title: String!, $body: String, $assignees: [ID!]) {
  createIssue(input: { repositoryId: $repo, title: $title, body: $body, assigneeIds: $assignees }) { issue { id url } }
}''',
    {
      'repo': repositoryId,
      'title': title,
      'body': body,
      'assignees': assigneeIds,
    },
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
