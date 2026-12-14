/// What GitDash asks of macOS through its runner (`MainFlutterWindow.swift`):
/// the Keychain, opening links, and the window's appearance. A small
/// channel of its own instead of a package for each.
library;

import 'dart:developer' as developer;

import 'package:flutter/services.dart';

const _channel = MethodChannel('gitdash/native');

/// The GitHub token in the macOS Keychain.
abstract final class Keychain {
  /// The saved token, if there is one.
  static Future<String?> load() async {
    try {
      final token = await _channel.invokeMethod<String>('keychainLoad');
      return (token == null || token.isEmpty) ? null : token;
    } on PlatformException catch (e) {
      developer.log('keychain: ${e.message}', name: 'gitdash');
      return null;
    }
  }

  /// Saves `token`, replacing any saved before.
  static Future<void> save(String token) =>
      _channel.invokeMethod<void>('keychainSave', token);

  /// Forgets the saved token (signing out).
  static Future<void> delete() async {
    try {
      await _channel.invokeMethod<void>('keychainDelete');
    } on PlatformException catch (e) {
      developer.log('keychain: ${e.message}', name: 'gitdash');
    }
  }
}

/// Opens `url` in the user's browser.
Future<void> openUrl(String url) async {
  try {
    await _channel.invokeMethod<void>('openUrl', url);
  } on PlatformException catch (e) {
    developer.log('openUrl: ${e.message}', name: 'gitdash');
  }
}

/// Puts `text` on the clipboard.
Future<void> setClipboard(String text) =>
    Clipboard.setData(ClipboardData(text: text));

/// Sets the window's appearance (its traffic lights and the system's
/// controls): `light`, `dark`, or null to follow the system.
Future<void> setWindowAppearance(String? appearance) async {
  try {
    await _channel.invokeMethod<void>('setAppearance', appearance);
  } on PlatformException catch (e) {
    developer.log('appearance: ${e.message}', name: 'gitdash');
  }
}
