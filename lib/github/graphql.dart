/// GitHub's GraphQL API (https://docs.github.com/en/graphql).
library;

import 'dart:convert';
import 'dart:developer' as developer;

import 'github.dart';

const _endpoint = 'https://api.github.com/graphql';

/// Why a request failed.
sealed class GitHubError implements Exception {
  const GitHubError();
}

/// The token is no longer good (revoked, expired): sign in again.
class Unauthorized extends GitHubError {
  const Unauthorized();

  @override
  String toString() => 'GitHub refused the token';
}

/// Anything else: what went wrong.
class OtherError extends GitHubError {
  const OtherError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A JSON object.
typedef Json = Map<String, dynamic>;

/// Runs `query` with `variables` as `token`, and returns its `data`.
Future<Json> query(
  String token,
  String query, [
  Json variables = const {},
]) async {
  final HttpReply response;
  try {
    response = await post(
      _endpoint,
      jsonEncode({'query': query, 'variables': variables}),
      {'Authorization': 'bearer $token', 'Content-Type': 'application/json'},
    );
  } catch (e) {
    throw OtherError(e.toString());
  }
  if (response.status == 401) throw const Unauthorized();
  if (!response.ok) throw OtherError('GitHub: HTTP ${response.status}');

  final Json reply;
  try {
    reply = jsonDecode(response.body) as Json;
  } catch (e) {
    throw OtherError('GitHub: $e');
  }
  final errors = (reply['errors'] as List?) ?? const [];
  // Errors beside data are partial failures (an organization that hides
  // its projects from OAuth Apps, say): keep what came.
  for (final error in errors) {
    developer.log('GitHub: ${error['message']}', name: 'gitdash');
  }
  final data = reply['data'];
  if (data is Json) return data;
  if (errors.isNotEmpty) throw OtherError('${errors.first['message']}');
  throw const OtherError('GitHub sent no data');
}
