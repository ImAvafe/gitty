/// Figma "Profile": the signed-in user's avatar and name; gray on hover.
/// Pressing it opens Figma "ProfileMenu": the appearance, and Sign out.
library;

import 'package:flutter/widgets.dart';
import 'package:remix/remix.dart';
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
    final src = login.isEmpty && url == null
        ? null
        : url ?? 'https://github.com/$login.png?size=${(size * 2).round()}';
    // The picture paints over the initial once it loads; while it loads,
    // or if it can't, the initial shows.
    return RemixAvatar(
      label: login.isEmpty ? '' : login.substring(0, 1),
      foregroundImage: src == null ? null : NetworkImage(src),
      onForegroundImageError: src == null ? null : (_, _) {},
      style: RemixAvatarStyle()
          .square(size)
          .borderRadius(.all(TwRadius.full()))
          .color(GD.primary())
          .label(text(TwText.xs, weight: semibold, color: GD.primaryForeground))
          .merge(
            RemixAvatarStyle(container: BoxStyler().clipBehavior(.antiAlias)),
          ),
    );
  }
}
