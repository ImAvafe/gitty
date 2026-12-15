/// Figma "Page" (Flutter has a `Page` of its own): the selected view's title, then its issues: a repository's
/// board ([IssuesPage]), the Inbox ([InboxPage]) or the Assigned list. The
/// lists scroll under the title; a board doesn't, its columns scroll their
/// own cards.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../state/issues.dart';
import '../state/navigation.dart';
import '../state/repositories.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'icon.dart';
import 'inbox_page.dart';
import 'issues_page.dart';
import 'task_section_list.dart';

class MainPage extends SignalWidget {
  const MainPage({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = navigation.selected.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TitleStrip(),
        Expanded(
          // The content reaches the window's right edge, so its scroll bar
          // sits there; the title and banner keep the page's `px-8`.
          child: Padding(
            padding: const EdgeInsets.only(left: 32, top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 20,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 32),
                  child: Row(
                    spacing: 12,
                    children: [
                      if (!navigation.sidebarOpen.value)
                        IconButton(
                          Icons.sidebar,
                          onPress: () => navigation.sidebarOpen.value = true,
                        ),
                      Expanded(
                        child: Label(
                          nav.title,
                          size: TwText.xl,
                          weight: semibold,
                          height: 32,
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                ),
                if (repositories.error.value case final error?)
                  Padding(
                    padding: const EdgeInsets.only(right: 32),
                    child: _ErrorBanner(error),
                  ),
                Expanded(
                  child: switch (nav) {
                    InboxNav() => const InboxPage(),
                    AssignedNav() => SingleChildScrollView(
                      padding: const EdgeInsets.only(right: 32, bottom: 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (repo, items) in issues.assigned())
                            TaskSectionList(name: repo, items: items),
                        ],
                      ),
                    ),
                    _ => switch (nav.repository) {
                      final repo? => IssuesPage(repo, key: ValueKey(repo)),
                      null => const SizedBox.shrink(),
                    },
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// What last failed with GitHub (a fetch, a change it refused), until
/// dismissed or the next try.
class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Box(
    style: BoxStyler()
        .padding(
          .symmetric(horizontal: TwSpacing.s3(), vertical: TwSpacing.s2()),
        )
        .borderRadius(.all(TwRadius.lg()))
        .border(.all(.color(GD.destructive()))),
    child: Row(
      spacing: 12,
      children: [
        Expanded(child: Label(message, size: baseText)),
        IconButton(
          Icons.dismiss,
          onPress: () => repositories.error.value = null,
        ),
      ],
    ),
  );
}
