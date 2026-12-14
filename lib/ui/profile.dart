/// Figma "Profile": the signed-in user's avatar and name; gray on hover.
/// Pressing it opens Figma "ProfileMenu": the appearance, and Sign out.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../state/preferences.dart';
import '../state/user.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'icon.dart';
import 'menu.dart';

class Profile extends StatefulWidget {
  const Profile({super.key});

  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) => Menu(
    controller: _menu,
    entries: _profileMenu,
    child: PressableBox(
      mouseCursor: buttonCursor,
      onPress: _menu.open,
      style: BoxStyler()
          .padding(
            .symmetric(
              horizontal: TwSpacing.s2_5(),
              vertical: TwSpacing.s1_5(),
            ),
          )
          .borderRadius(.all(TwRadius.md()))
          .onHovered(.color(GD.sidebarAccent())),
      child: SignalBuilder(
        builder: (context) => Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Avatar(login: userState.login),
            Flexible(
              child: Label(userState.login, weight: semibold, maxLines: 1),
            ),
          ],
        ),
      ),
    ),
  );

  List<MenuEntry> _profileMenu() {
    final current = preferences.appearance.peek();
    MenuItem choice(String label, Appearance appearance) => MenuItem(
      label,
      checked: current == appearance,
      onSelect: () => preferences.setAppearance(appearance),
    );
    return [
      const MenuTitle('Appearance'),
      choice('System', Appearance.system),
      choice('Light', Appearance.light),
      choice('Dark', Appearance.dark),
      const MenuSeparator(),
      MenuItem('Sign out', icon: Icons.arrowExit, onSelect: userState.signOut),
    ];
  }
}

/// The user's avatar: their GitHub picture, over their initial while it
/// loads (or if it can't).
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.login, this.size = 24, this.url});

  final String login;
  final double size;

  /// The picture's address; GitHub's for `login` if null.
  final String? url;

  @override
  Widget build(BuildContext context) {
    final initial = Box(
      style: BoxStyler()
          .size(size, size)
          .borderRadius(.all(TwRadius.full()))
          .color(GD.primary())
          .alignment(.center),
      child: Label(
        login.isEmpty ? '' : login.substring(0, 1),
        size: TwText.xs,
        weight: semibold,
        color: GD.primaryForeground,
      ),
    );
    if (login.isEmpty && url == null) return initial;
    final src =
        url ?? 'https://github.com/$login.png?size=${(size * 2).round()}';
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: Image.network(
          src,
          width: size,
          height: size,
          fit: BoxFit.cover,
          frameBuilder: (context, child, frame, _) =>
              frame == null ? initial : child,
          errorBuilder: (context, _, _) => initial,
        ),
      ),
    );
  }
}
