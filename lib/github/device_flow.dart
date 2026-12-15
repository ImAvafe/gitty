/// OAuth's device flow
/// (https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps#device-flow):
/// GitDash asks GitHub for a code, the user enters it at
/// github.com/login/device, and GitDash polls until GitHub hands over a
/// token.
library;

import 'dart:convert';

import 'github.dart';

/// What the user needs to sign in: the code to enter and where.
class DeviceCode {
  const DeviceCode({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUri,
    required this.expiresIn,
    required this.interval,
  });

  factory DeviceCode.fromJson(Map<String, dynamic> json) => DeviceCode(
    deviceCode: json['device_code'] as String,
    userCode: json['user_code'] as String,
    verificationUri: json['verification_uri'] as String,
    expiresIn: (json['expires_in'] as num).toInt(),
    interval: (json['interval'] as num).toInt(),
  );

  /// GitDash's handle on this sign-in; never shown.
  final String deviceCode;

  /// The code the user types at `verificationUri`.
  final String userCode;
  final String verificationUri;

  /// Seconds until the code expires.
  final int expiresIn;

  /// Seconds to wait between polls.
  final int interval;
}

/// Why the device flow ended without a token.
class SignInFailure implements Exception {
  const SignInFailure(this.message, [this.code]);

  factory SignInFailure.of(String code, String? description) {
    final message = switch (code) {
      'expired_token' =>
        'The code expired before it was entered. Codes last 15 minutes.',
      'access_denied' => 'The authorization was cancelled on GitHub.',
      _ => description ?? "GitHub didn't sign you in.",
    };
    return SignInFailure(message, code);
  }

  /// GitHub's error code (`expired_token`, `access_denied`, ...), if it
  /// sent one.
  final String? code;

  /// What happened, for the user.
  final String message;

  @override
  String toString() => message;
}

/// Asks GitHub for a code to show the user.
Future<DeviceCode> requestCode() async {
  final body = _form({'client_id': clientId, 'scope': scopes});
  final response = await _post('https://github.com/login/device/code', body);
  try {
    return DeviceCode.fromJson(jsonDecode(response) as Map<String, dynamic>);
  } catch (e) {
    throw SignInFailure('device code: $e');
  }
}

/// Polls GitHub until the user has entered `code`: the access token, or
/// null when `keepGoing` turns false (the user cancelled). Throws
/// [SignInFailure] when GitHub says no (denied, expired).
Future<String?> waitForToken(DeviceCode code, bool Function() keepGoing) async {
  final body = _form({
    'client_id': clientId,
    'device_code': code.deviceCode,
    'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
  });
  var interval = code.interval < 1 ? 1 : code.interval;
  while (true) {
    await Future<void>.delayed(Duration(seconds: interval));
    if (!keepGoing()) return null;
    final response = await _post(
      'https://github.com/login/oauth/access_token',
      body,
    );
    final Map<String, dynamic> answer;
    try {
      answer = jsonDecode(response) as Map<String, dynamic>;
    } catch (e) {
      throw SignInFailure('access token: $e');
    }
    final token = answer['access_token'] as String?;
    if (token != null) return token;
    switch (answer['error'] as String?) {
      case 'authorization_pending':
        break;
      // GitHub wants polls further apart: it says how far.
      case 'slow_down':
        interval = (answer['interval'] as num?)?.toInt() ?? interval + 5;
      case final String error:
        throw SignInFailure.of(error, answer['error_description'] as String?);
      case null:
        throw const SignInFailure('GitHub sent no token');
    }
  }
}

Future<String> _post(String url, String body) async {
  final HttpReply response;
  try {
    response = await post(url, body, {
      'Accept': 'application/json',
      'Content-Type': 'application/x-www-form-urlencoded',
    });
  } catch (e) {
    throw SignInFailure(e.toString());
  }
  if (!response.ok) throw SignInFailure('$url: HTTP ${response.status}');
  return response.body;
}

/// A form body (`application/x-www-form-urlencoded`).
String _form(Map<String, String> fields) => fields.entries
    .map(
      (e) =>
          '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
    )
    .join('&');
