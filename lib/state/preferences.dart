/// The user's preferences: the appearance (the profile menu's System,
/// Light or Dark), kept on the device.
library;

import 'package:flutter/widgets.dart';
import 'package:signals/signals_flutter.dart';

import '../github/native.dart';
import 'store.dart' as store;

enum Appearance { system, light, dark }

final preferences = Preferences._();

class Preferences {
  Preferences._()
    : appearance = signal(switch (store.load().appearance) {
        'light' => Appearance.light,
        'dark' => Appearance.dark,
        _ => Appearance.system,
      });

  final Signal<Appearance> appearance;

  /// Shows the saved appearance (at startup).
  void apply() => setWindowAppearance(_name(appearance.peek()));

  /// Shows `appearance` and keeps it.
  void setAppearance(Appearance value) {
    appearance.value = value;
    final name = _name(value);
    setWindowAppearance(name);
    store.update((saved) => saved.appearance = name);
  }

  /// The brightness to draw in, given the system's.
  Brightness brightness(Brightness system) => switch (appearance.value) {
    Appearance.system => system,
    Appearance.light => Brightness.light,
    Appearance.dark => Brightness.dark,
  };

  static String? _name(Appearance a) => switch (a) {
    Appearance.system => null,
    Appearance.light => 'light',
    Appearance.dark => 'dark',
  };
}
