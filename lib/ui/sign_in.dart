/// Figma "Sign in (device flow)": the screen shown until the user is signed
/// in. Welcome (Sign in with GitHub), then EnterCode (the code, Copy, Open
/// GitHub, Cancel, waiting), or Failed (why, Try again).
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../state/user.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'icon.dart';

class SignInScreen extends SignalWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context) => Box(
    style: BoxStyler().color(GD.background()),
    child: Stack(
      children: [
        // The window has no title bar: this strip drags it.
        const Positioned(top: 0, left: 0, right: 0, child: TitleStrip()),
        Center(
          child: SizedBox(
            width: 360,
            child: switch (userState.signIn.value) {
              Restoring() || SignedIn() => const SizedBox.shrink(),
              SignedOut() => const _Welcome(requesting: false),
              RequestingCode() => const _Welcome(requesting: true),
              EnterCode(:final userCode) => _EnterCode(userCode),
              Failed(:final message, :final code) => _Failed(message, code),
            },
          ),
        ),
      ],
    ),
  );
}

/// The content column: centered, `gap-6`.
Widget _content(List<Widget> children) =>
    Column(mainAxisSize: MainAxisSize.min, spacing: 24, children: children);

/// A heading: an optional small title, the title, and a line under it.
class _Heading extends StatelessWidget {
  const _Heading(this.title, this.body, {this.eyebrow});

  final String? eyebrow;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 8,
    children: [
      if (eyebrow case final eyebrow?)
        Label(
          eyebrow,
          size: TwText.base,
          weight: semibold,
          color: GD.mutedForeground,
        ),
      Label(title, size: TwText.xl, weight: semibold),
      Label(
        body,
        size: TwText.base,
        weight: medium,
        color: GD.mutedForeground,
        align: TextAlign.center,
      ),
    ],
  );
}

/// Figma "Button / primary" with the GitHub mark (`wide`: the column's
/// width).
Widget _primary(
  String label,
  VoidCallback onPress, {
  bool wide = false,
  bool enabled = true,
}) => Button(
  label,
  onPress: onPress,
  leading: Icons.github,
  expand: wide,
  enabled: enabled,
  horizontal: 16,
  vertical: 10,
  size: TwText.base,
);

/// Figma "Button / secondary" (`compact`: `px-3 py-1.5`).
Widget _secondary(String label, VoidCallback onPress, {bool compact = false}) =>
    Button(
      label,
      onPress: onPress,
      variant: ButtonVariant.secondary,
      horizontal: compact ? 12 : 16,
      vertical: compact ? 6 : 10,
      size: TwText.base,
    );

/// Figma "SignIn / Welcome".
class _Welcome extends StatelessWidget {
  const _Welcome({required this.requesting});

  final bool requesting;

  @override
  Widget build(BuildContext context) => _content([
    const _Heading(
      'Sign in to GitDash',
      'Your GitHub Projects as boards. Sign in with GitHub to get started.',
      eyebrow: 'GitDash',
    ),
    _primary(
      requesting ? 'Asking GitHub…' : 'Sign in with GitHub',
      userState.startSignIn,
      wide: true,
      enabled: !requesting,
    ),
    const Label(
      'GitDash talks to GitHub directly. Your token stays in your keychain.',
      size: TwText.sm,
      weight: medium,
      color: GD.mutedForeground,
      align: TextAlign.center,
    ),
  ]);
}

/// Figma "SignIn / EnterCode".
class _EnterCode extends StatefulWidget {
  const _EnterCode(this.code);

  final String code;

  @override
  State<_EnterCode> createState() => _EnterCodeState();
}

class _EnterCodeState extends State<_EnterCode> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) => _content([
    const _Heading(
      'Enter this code on GitHub',
      'We opened github.com/login/device in your browser and copied the code.',
    ),
    Box(
      style: BoxStyler()
          .padding(.only(left: 24, right: 12, top: 12, bottom: 12))
          .borderRadius(.all(TwRadius.xl()))
          .border(.all(.color(GD.border())))
          .color(GD.card()),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        spacing: 12,
        children: [
          StyledText(
            widget.code,
            style: TextStyler()
                .fontFamily(fontMono)
                .fontSize(28)
                .fontWeight(semibold)
                .letterSpacing(1)
                .color(GD.foreground()),
          ),
          _secondary(_copied ? 'Copied' : 'Copy', () {
            userState.copyCode();
            setState(() => _copied = true);
          }, compact: true),
        ],
      ),
    ),
    Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        _primary('Open GitHub', userState.openDevicePage),
        _secondary('Cancel', userState.cancelSignIn),
      ],
    ),
    Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Box(
          style: BoxStyler()
              .size(8, 8)
              .borderRadius(.all(TwRadius.full()))
              .color(GD.success()),
        ),
        const Label(
          'Waiting for you to authorize GitDash…',
          size: TwText.sm,
          weight: medium,
          color: GD.mutedForeground,
        ),
      ],
    ),
  ]);
}

/// Figma "SignIn / Failed".
class _Failed extends StatelessWidget {
  const _Failed(this.message, this.code);

  final String message;
  final String? code;

  @override
  Widget build(BuildContext context) => _content([
    _Heading('Sign-in didn’t finish', message),
    if (code case final code?)
      Box(
        style: BoxStyler()
            .padding(
              .symmetric(horizontal: TwSpacing.s3(), vertical: TwSpacing.s2()),
            )
            .borderRadius(.all(TwRadius.lg()))
            .border(.all(.color(GD.border())))
            .color(GD.card()),
        child: StyledText(
          code,
          style: TextStyler()
              .fontFamily(fontMono)
              .fontSize(14)
              .fontWeight(medium)
              .color(GD.destructive()),
        ),
      ),
    _primary('Try again', userState.startSignIn),
  ]);
}
