/// GitDash's theme: the Figma file's semantic colors (its "Theme / Light"
/// and "Theme / Dark" collections) as Mix color tokens, over the Tailwind
/// tokens of `tw_scope.dart` (spacing, radii, text sizes, shadows). The app
/// follows the system's appearance unless the profile menu picks one.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';

import 'tw_scope.dart';

export 'tw_scope.dart';

/// Mona Sans, the app's font (bundled in `assets/fonts`).
const fontSans = 'MonaSans';

/// Roboto Mono, for the sign-in code (bundled in `assets/fonts`).
const fontMono = 'RobotoMono';

/// GitDash's semantic colors.
abstract final class GD {
  static const background = ColorToken('gd-background');
  static const foreground = ColorToken('gd-foreground');

  /// Behind the terminal: a shade darker than `background`.
  static const terminal = ColorToken('gd-terminal');
  static const card = ColorToken('gd-card');
  static const popover = ColorToken('gd-popover');
  static const primary = ColorToken('gd-primary');
  static const primaryForeground = ColorToken('gd-primary-foreground');
  static const primaryHover = ColorToken('gd-primary-hover');
  static const primaryActive = ColorToken('gd-primary-active');
  static const secondary = ColorToken('gd-secondary');
  static const secondaryHover = ColorToken('gd-secondary-hover');
  static const secondaryActive = ColorToken('gd-secondary-active');
  static const muted = ColorToken('gd-muted');
  static const mutedForeground = ColorToken('gd-muted-foreground');
  static const accent = ColorToken('gd-accent');
  static const success = ColorToken('gd-success');
  static const warning = ColorToken('gd-warning');
  static const border = ColorToken('gd-border');
  static const input = ColorToken('gd-input');

  /// A text box's border while it has focus.
  static const inputFocus = ColorToken('gd-input-focus');
  static const ring = ColorToken('gd-ring');
  static const caret = ColorToken('gd-caret');
  static const selection = ColorToken('gd-selection');
  static const sidebar = ColorToken('gd-sidebar');
  static const sidebarPrimary = ColorToken('gd-sidebar-primary');

  /// The selected sidebar row, hovered.
  static const sidebarPrimaryHover = ColorToken('gd-sidebar-primary-hover');
  static const sidebarAccent = ColorToken('gd-sidebar-accent');
  static const sidebarBorder = ColorToken('gd-sidebar-border');
  static const statusTodo = ColorToken('gd-status-todo');
  static const statusInProgress = ColorToken('gd-status-in-progress');
  static const statusDone = ColorToken('gd-status-done');
  static const statusNone = ColorToken('gd-status-none');

  /// Monochrome icons' tint.
  static const icon = ColorToken('gd-icon');
  static const destructive = ColorToken('gd-destructive');
  static const destructiveForeground = ColorToken('gd-destructive-foreground');

  /// A board column a dragged card can be dropped on.
  static const dropTarget = ColorToken('gd-drop-target');

  /// A board card, hovered: a shade off `card`.
  static const cardHover = ColorToken('gd-card-hover');

  /// A list row (a task in a list), hovered.
  static const rowHover = ColorToken('gd-row-hover');

  /// Text quieter than `mutedForeground`'s (an issue's number).
  static const foregroundFaint = ColorToken('gd-foreground-faint');

  /// Behind a modal.
  static const backdrop = ColorToken('gd-backdrop');
}

final _light = <ColorToken, Color>{
  GD.background: Color(0xFFF9FAFB),
  GD.terminal: Color(0xFFF4F5F7),
  GD.foreground: Color(0xFF1F2937),
  GD.card: Color(0xFFFFFFFF),
  GD.popover: Color(0xFFFFFFFF),
  GD.primary: Color(0xFF1F2937),
  GD.primaryForeground: Color(0xFFFFFFFF),
  GD.primaryHover: Color(0xFF374151),
  GD.primaryActive: Color(0xFF111827),
  GD.secondary: Color(0xFFF3F4F6),
  GD.secondaryHover: Color(0xFFE5E7EB),
  GD.secondaryActive: Color(0xFFD1D5DB),
  GD.muted: Color(0xFFF3F4F6),
  GD.mutedForeground: Color(0xFF6B7280),
  GD.accent: Color(0xFFE5E7EB),
  GD.success: Color(0xFF10B981),
  GD.warning: Color(0xFFFBBF24),
  GD.border: Color(0xFFE5E7EB),
  GD.input: Color(0xFFD1D5DB),
  GD.inputFocus: Color(0xFF9CA3AF),
  GD.ring: Color(0xFF34D399),
  GD.caret: Color(0xFF1F2937),
  GD.selection: Color(0x336B7280),
  GD.sidebar: Color(0xFFF3F4F6),
  GD.sidebarPrimary: Color(0xFFD1D5DB),
  GD.sidebarPrimaryHover: Color(0xFFC4C8CF),
  GD.sidebarAccent: Color(0xFFE5E7EB),
  GD.sidebarBorder: Color(0xFFE5E7EB),
  GD.statusTodo: Color(0xFF10B981),
  GD.statusInProgress: Color(0xFFF97316),
  GD.statusDone: Color(0xFFA855F7),
  GD.statusNone: Color(0xFFD1D5DB),
  GD.icon: Color(0xFF242424),
  GD.destructive: Color(0xFFEF4444),
  GD.destructiveForeground: Color(0xFFFFFFFF),
  GD.dropTarget: Color(0x4DFFFFFF),
  GD.cardHover: Color(0xFFF9FAFB),
  GD.rowHover: Color(0xFFF3F4F6),
  GD.foregroundFaint: Color(0xFF4B5563),
  GD.backdrop: Color(0x33111827),
};

final _dark = <ColorToken, Color>{
  GD.background: Color(0xFF161618),
  GD.terminal: Color(0xFF121214),
  GD.foreground: Color(0xFFE6E6E9),
  GD.card: Color(0xFF1F1F23),
  GD.popover: Color(0xFF242428),
  GD.primary: Color(0xFFE6E6E9),
  GD.primaryForeground: Color(0xFF161618),
  GD.primaryHover: Color(0xFFF4F4F5),
  GD.primaryActive: Color(0xFFD4D4D8),
  GD.secondary: Color(0xFF313139),
  GD.secondaryHover: Color(0xFF393943),
  GD.secondaryActive: Color(0xFF3A3A40),
  GD.muted: Color(0xFF28282D),
  GD.mutedForeground: Color(0xFF85858E),
  GD.accent: Color(0xFF303036),
  GD.success: Color(0xFF10B981),
  GD.warning: Color(0xFFFBBF24),
  GD.border: Color(0xFF2C2C31),
  GD.input: Color(0xFF3A3A40),
  GD.inputFocus: Color(0xFFA0A0A8),
  GD.ring: Color(0xFF34D399),
  GD.caret: Color(0xFFE6E6E9),
  GD.selection: Color(0x26FFFFFF),
  GD.sidebar: Color(0xFF1B1B1E),
  GD.sidebarPrimary: Color(0xFF36363C),
  GD.sidebarPrimaryHover: Color(0xFF3F3F46),
  GD.sidebarAccent: Color(0xFF2A2A2F),
  GD.sidebarBorder: Color(0xFF2C2C31),
  GD.statusTodo: Color(0xFF34D399),
  GD.statusInProgress: Color(0xFFFB923C),
  GD.statusDone: Color(0xFFC084FC),
  GD.statusNone: Color(0xFF3A3A40),
  GD.icon: Color(0xFFD6D6DB),
  GD.destructive: Color(0xFFF87171),
  GD.destructiveForeground: Color(0xFF161618),
  GD.dropTarget: Color(0x07FFFFFF),
  GD.cardHover: Color(0xFF25252A),
  GD.rowHover: Color(0xFF1C1C1F),
  GD.foregroundFaint: Color(0xFFA0A0A8),
  GD.backdrop: Color(0x66000000),
};

/// The app's tokens in `brightness`: the Tailwind ones and GitDash's
/// colors. It sits above the app's navigator and overlay, so menus and
/// modals see it too.
Widget gitdashScope({required Brightness brightness, required Widget child}) =>
    MixScope(
      colors: {
        ...twColors,
        ...(brightness == Brightness.dark ? _dark : _light),
      },
      spaces: twSpaces,
      doubles: twDoubles,
      radii: twRadii,
      breakpoints: twBreakpoints,
      boxShadows: twBoxShadows,
      shadows: twTextShadows,
      textStyles: twTextStyles,
      fontWeights: twFontWeights,
      tokens: twMiscTokens,
      child: child,
    );

/// Text in Mona Sans at a Tailwind size (`TwText`), `weight`, in `color`.
TextStyler text(
  TextStyleToken size, {
  FontWeight weight = FontWeight.w400,
  ColorToken color = GD.foreground,
}) => TextStyler()
    .style(size.mix())
    .fontFamily(fontSans)
    .fontWeight(weight)
    .color(color());

/// The size of the app's body text (task titles, sidebar rows, fields,
/// descriptions and comments): Tailwind's `text-sm`, 14px, for now.
const baseText = TwText.sm;

/// Figma's weights, each drawn a step lighter. Flutter's text on macOS
/// comes out heavier than the same font in Figma and in native apps (see
/// flutter/flutter#67034), so Figma's Medium is drawn with Mona Sans
/// Regular and its SemiBold with Medium, which match it on screen.
const medium = FontWeight.w400;
const semibold = FontWeight.w500;

/// Tailwind's `shadow-lg`, as a decoration to merge into a box's.
final shadowLg = BoxDecorationMix.create(boxShadow: TwShadow.lg.mix());

/// The cursor over buttons: the arrow, as over native macOS buttons, not
/// the web's pointing hand.
const MouseCursor buttonCursor = MouseCursor.defer;
