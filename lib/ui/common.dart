/// Small pieces the interface shares: the title strip, icon buttons, text
/// buttons (Figma "Button"), text fields and a hover tracker.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';
import 'package:signals/signals_flutter.dart';
import 'package:window_manager/window_manager.dart';

import '../theme/gitdash_theme.dart';
import 'icon.dart';

/// Whether Command is held: rows that Command and a key go to show that
/// key ([ShortcutHint]). The interface keeps it up to date.
final commandHeld = signal(false);

/// The key (a digit or a letter) that, with Command, goes to its row; it
/// shows at the row's end while Command is held.
class ShortcutHint extends StatelessWidget {
  const ShortcutHint(this.shortcut, {super.key});

  final String shortcut;

  @override
  Widget build(BuildContext context) => Box(
    style: BoxStyler()
        .width(18)
        .height(18)
        .borderRadius(.all(TwRadius.sm()))
        .border(.all(.color(GD.border())))
        .alignment(Alignment.center),
    child: Label(
      shortcut,
      size: TwText.xs,
      weight: FontWeight.w500,
      color: GD.mutedForeground,
      height: 16,
    ),
  );
}

/// The height of the strip at the window's top that holds the traffic
/// lights and drags the window (the window has no system title bar).
const titleBarHeight = 28.0;

/// That strip, on top of a pane: dragging it moves the window.
class TitleStrip extends StatelessWidget {
  const TitleStrip({super.key});

  @override
  Widget build(BuildContext context) => const DragToMoveArea(
    child: SizedBox(height: titleBarHeight, width: double.infinity),
  );
}

/// Builds its child knowing whether the pointer is over it.
class HoverBuilder extends StatefulWidget {
  const HoverBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, bool hovered) builder;

  @override
  State<HoverBuilder> createState() => _HoverBuilderState();
}

class _HoverBuilderState extends State<HoverBuilder> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: widget.builder(context, _hovered),
  );
}

/// An icon that responds to presses, gray on hover: the sidebar's bell and
/// toggle (`p-0.5`, 24pt), the modal's small buttons (`p-1`).
class IconButton extends StatelessWidget {
  const IconButton(
    this.icon, {
    super.key,
    required this.onPress,
    this.size = 24,
    this.padding = 2,
    this.hover = GD.sidebarAccent,
    this.color,
  });

  final Icons icon;
  final VoidCallback onPress;
  final double size;
  final double padding;
  final ColorToken hover;
  final ColorToken? color;

  @override
  Widget build(BuildContext context) => RemixIconButton(
    mouseCursor: buttonCursor,
    onPressed: onPress,
    icon: icon.glyphFor(size),
    // GitIcon draws the GitHub mark (not a glyph) and colored icons.
    iconBuilder: (context, _, _) => GitIcon(icon, size: size, color: color),
    style: RemixIconButtonStyle()
        .padding(.all(padding))
        .borderRadius(.all(TwRadius.md()))
        .onHovered(RemixIconButtonStyle().color(hover())),
  );
}

/// Figma "Button"'s `variant`, and `destructive` (red: it deletes).
enum ButtonVariant { primary, secondary, destructive }

/// Figma "Button": `label` in `text-sm` semibold, `px-3 py-1.5`, primary
/// (filled with the theme's primary color) or secondary (gray). Faded and
/// inert while not `enabled`.
class Button extends StatelessWidget {
  const Button(
    this.label, {
    super.key,
    required this.onPress,
    this.variant = ButtonVariant.primary,
    this.enabled = true,
    this.leading,
    this.expand = false,
    this.horizontal = 12,
    this.vertical = 6,
    this.size = TwText.sm,
  });

  final String label;
  final VoidCallback onPress;
  final ButtonVariant variant;
  final bool enabled;

  /// An icon before the label (the sign-in button's GitHub mark).
  final Icons? leading;

  /// Fills its row's width, the label centered.
  final bool expand;

  /// Its padding: Figma's `px-3 py-1.5` unless given.
  final double horizontal;
  final double vertical;

  /// Its label's size: Figma's `text-sm` unless given.
  final TextStyleToken size;

  @override
  Widget build(BuildContext context) {
    final (fill, hover, label) = switch (variant) {
      ButtonVariant.primary => (
        GD.primary,
        GD.primaryHover,
        GD.primaryForeground,
      ),
      ButtonVariant.secondary => (
        GD.secondary,
        GD.secondaryHover,
        GD.foreground,
      ),
      ButtonVariant.destructive => (
        GD.destructive,
        GD.destructive,
        GD.destructiveForeground,
      ),
    };
    final button = RemixButton(
      mouseCursor: buttonCursor,
      label: this.label,
      enabled: enabled,
      onPressed: onPress,
      leadingIconBuilder: leading == null
          ? null
          : (context, _, _) => GitIcon(leading!, size: 20, color: label),
      style: RemixButtonStyle()
          .padding(.symmetric(horizontal: horizontal, vertical: vertical))
          .spacing(8)
          .borderRadius(.all(TwRadius.lg()))
          .color(fill())
          .label(text(size, weight: semibold, color: label))
          .merge(
            expand
                ? RemixButtonStyle()
                      .constraints(.minWidth(double.infinity))
                      .flex(FlexStyler().mainAxisAlignment(.center))
                : null,
          )
          .onHovered(RemixButtonStyle().color(hover())),
    );
    return Opacity(opacity: enabled ? 1 : 0.6, child: button);
  }
}

/// GitDash's text field (Remix's), in Mona Sans with the theme's caret and
/// selection colors. Return runs `onSubmitted` when it has one (a field
/// of several lines without one takes Return for a new line). `onEscape`
/// runs when Escape is pressed in it. A click anywhere else lets go of it.
class GitTextField extends StatelessWidget {
  const GitTextField({
    super.key,
    required this.controller,
    this.focusNode,
    this.hint,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.onEscape,
    this.size = baseText,
    this.weight = FontWeight.w400,
    this.maxLines = 1,
    this.minLines,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? hint;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onEscape;
  final TextStyleToken size;
  final FontWeight weight;
  final int? maxLines;
  final int? minLines;

  @override
  Widget build(BuildContext context) {
    final field = DefaultSelectionStyle(
      selectionColor: GD.selection.resolve(context),
      cursorColor: GD.caret.resolve(context),
      child: RemixTextField(
        controller: controller,
        focusNode: focusNode,
        hintText: hint,
        autofocus: autofocus,
        autocorrect: false,
        enableSuggestions: false,
        maxLines: maxLines,
        minLines: minLines,
        // A field that submits takes Return for it, even when its text
        // wraps over several lines; others take it for a new line.
        keyboardType: maxLines == 1 || onSubmitted != null
            ? null
            : TextInputType.multiline,
        textInputAction: onSubmitted != null ? TextInputAction.done : null,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        // Only called while it has the focus; on macOS Flutter keeps it by
        // default.
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        style: RemixTextFieldStyle(
          text: text(size, weight: weight),
          hintText: text(size, weight: weight, color: GD.mutedForeground),
          cursorColor: GD.caret.resolve(context),
          cursorWidth: 1.5,
        ),
      ),
    );
    if (onEscape == null) return field;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          onEscape!();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: field,
    );
  }
}

/// A plain line of text in a Tailwind size.
class Label extends StatelessWidget {
  const Label(
    this.value, {
    super.key,
    this.size = baseText,
    this.weight = FontWeight.w400,
    this.color = GD.foreground,
    this.maxLines,
    this.align,
    this.height,
  });

  final String value;
  final TextStyleToken size;
  final FontWeight weight;
  final ColorToken color;
  final int? maxLines;
  final TextAlign? align;

  /// A line height in points, for lines set level with an icon.
  final double? height;

  @override
  Widget build(BuildContext context) {
    var style = text(size, weight: weight, color: color);
    if (maxLines != null) {
      style = style.maxLines(maxLines!).overflow(TextOverflow.ellipsis);
    }
    if (align != null) style = style.textAlign(align!);
    if (height != null) {
      style = style.height(height! / _fontSizes[size]!);
    }
    return StyledText(value, style: style);
  }
}

final _fontSizes = {
  TwText.xs: 12.0,
  TwText.sm: 14.0,
  TwText.base: 16.0,
  TwText.lg: 18.0,
  TwText.xl: 20.0,
};
