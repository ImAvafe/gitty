/// The signed-in user, and signing in with GitHub (OAuth device flow).
library;

import 'dart:developer' as developer;

import 'package:signals/signals_flutter.dart';

import '../github/api.dart' as api;
import '../github/device_flow.dart' as device_flow;
import '../github/graphql.dart';
import '../github/native.dart';
import 'docs.dart';
import 'issue_view.dart';
import 'issues.dart';
import 'repositories.dart';

class User {
  const User({required this.login, required this.id});

  /// GitHub login.
  final String login;

  /// The user's node id (owner of their personal Projects).
  final String id;
}

/// Where signing in is.
sealed class SignIn {
  const SignIn();
}

/// Looking for a saved token (at startup).
class Restoring extends SignIn {
  const Restoring();
}

/// No one is signed in, and nothing is under way.
class SignedOut extends SignIn {
  const SignedOut();
}

/// Asking GitHub for a code.
class RequestingCode extends SignIn {
  const RequestingCode();
}

/// Waiting for the user to enter `userCode` at `verificationUri` (opened
/// in their browser, the code on the clipboard).
class EnterCode extends SignIn {
  const EnterCode({required this.userCode, required this.verificationUri});

  final String userCode;
  final String verificationUri;
}

/// Signed in: [UserState.user] is set.
class SignedIn extends SignIn {
  const SignedIn();
}

/// It failed: why, and GitHub's error code if it sent one. Signing in
/// again starts over.
class Failed extends SignIn {
  const Failed(this.message, [this.code]);

  final String message;
  final String? code;
}

/// The signed-in user's token, if someone is signed in. Kept out of the
/// signals, so no view reads it.
String? get token => _token;
String? _token;

final userState = UserState._();

class UserState {
  UserState._();

  /// Null until someone signs in.
  final user = signal<User?>(null);
  final signIn = signal<SignIn>(const Restoring());

  /// Which sign-in is current: cancelling one moves it on, so the abandoned
  /// one's poll stops and its result is dropped.
  int _attempt = 0;

  /// The user's node id, empty when signed out.
  String get id => user.peek()?.id ?? '';

  /// The user's login, empty when signed out (tracked).
  String get login => user.value?.login ?? '';

  /// Signs in with the token saved in the Keychain, if there is one and
  /// GitHub still takes it. Call once, at startup.
  Future<void> restore() async {
    final saved = await Keychain.load();
    if (saved == null) {
      signIn.value = const SignedOut();
      return;
    }
    try {
      _signedIn(saved, await api.viewer(saved));
    } on Unauthorized {
      await Keychain.delete();
      signIn.value = const SignedOut();
    } on GitHubError catch (error) {
      // Offline, say: stay signed out for now, keeping the token.
      signIn.value = Failed("GitDash couldn't reach GitHub: $error");
    }
  }

  /// Starts the device flow: opens github.com/login/device, puts the code
  /// on the clipboard, and signs in once the user has entered it.
  Future<void> startSignIn() async {
    if (signIn.peek() case RequestingCode() || EnterCode()) return;
    signIn.value = const RequestingCode();
    final attempt = ++_attempt;
    bool current() => _attempt == attempt;
    try {
      await _deviceFlow(current);
    } on device_flow.SignInFailure catch (failure) {
      if (current()) signIn.value = Failed(failure.message, failure.code);
    } on GitHubError catch (error) {
      if (current()) signIn.value = Failed(error.toString());
    }
  }

  /// Stops the sign-in under way (the code screen's Cancel).
  void cancelSignIn() {
    _attempt++;
    signIn.value = const SignedOut();
  }

  /// Puts the code to enter on the clipboard again.
  void copyCode() {
    if (signIn.peek() case EnterCode(:final userCode)) setClipboard(userCode);
  }

  /// Opens GitHub's device page again.
  void openDevicePage() {
    if (signIn.peek() case EnterCode(:final verificationUri)) {
      openUrl(verificationUri);
    }
  }

  Future<void> _deviceFlow(bool Function() current) async {
    final code = await device_flow.requestCode();
    if (!current()) return;
    signIn.value = EnterCode(
      userCode: code.userCode,
      verificationUri: code.verificationUri,
    );
    setClipboard(code.userCode);
    openUrl(code.verificationUri);

    final token = await device_flow.waitForToken(code, current);
    if (token == null) return;
    final viewer = await api.viewer(token);
    if (!current()) return;
    try {
      await Keychain.save(token);
    } catch (error) {
      // Signed in all the same, until the app quits.
      developer.log('keychain: $error', name: 'gitdash');
    }
    _signedIn(token, viewer);
  }

  void _signedIn(String token, api.Viewer viewer) {
    _token = token;
    batch(() {
      user.value = User(login: viewer.login, id: viewer.id);
      signIn.value = const SignedIn();
    });
  }

  /// Signs out: forgets the token, here and in the Keychain, and the boards
  /// and issues fetched with it (signing in fetches them again).
  void signOut() {
    issues.list.value = const [];
    repositories.list.value = const [];
    issueView.forget();
    docs.forget();
    _token = null;
    Keychain.delete();
    batch(() {
      user.value = null;
      signIn.value = const SignedOut();
    });
  }
}
