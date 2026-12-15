/// GitHub, reached directly from the app: no server of GitDash's own.
/// Sign-in is OAuth's device flow (`device_flow.dart`), the token lives in
/// the macOS Keychain (`native.dart`), and data comes from the GraphQL API
/// (`graphql.dart`, `api.dart`, `details.dart`).
library;

import 'dart:convert';
import 'dart:io';

/// GitDash's OAuth App (device flow on). A client ID is public: device flow
/// needs no secret.
const clientId = 'Ov23li8mOOgvfehC5r5Z';

/// What the token may do: read and write Projects, read repositories and
/// their issues (private ones too), and see the user's organizations.
const scopes = 'project repo read:org';

/// The `User-Agent` GitHub's API requires.
const userAgent = 'GitDash';

final HttpClient _client = HttpClient()..userAgent = userAgent;

/// A plain HTTP reply.
class HttpReply {
  const HttpReply(this.status, this.body);

  final int status;
  final String body;

  bool get ok => status >= 200 && status < 300;
}

/// GETs `url` with `headers`.
Future<HttpReply> get(String url, Map<String, String> headers) async {
  final request = await _client.getUrl(Uri.parse(url));
  headers.forEach(request.headers.set);
  final response = await request.close();
  final text = await response.transform(utf8.decoder).join();
  return HttpReply(response.statusCode, text);
}

/// POSTs `body` to `url` with `headers`, using `dart:io` so GitDash needs no
/// HTTP package.
Future<HttpReply> post(
  String url,
  String body,
  Map<String, String> headers,
) async {
  final request = await _client.postUrl(Uri.parse(url));
  headers.forEach(request.headers.set);
  request.add(utf8.encode(body));
  final response = await request.close();
  final text = await response.transform(utf8.decoder).join();
  return HttpReply(response.statusCode, text);
}
