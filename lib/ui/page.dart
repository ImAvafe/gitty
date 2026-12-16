/// Figma "Page" (Flutter has a `Page` of its own): the selected view's title, then its issues: a repository's
/// board ([IssuesPage]), the Inbox ([InboxPage]) or the Assigned list. The
/// lists scroll under the title; a board doesn't, its columns scroll their
/// own cards. A doc opened from the docs sidebar shows in place of its
/// repository's board ([DocPage]), its name for the title, with a button
/// back to the board, the rendered/source toggle and Save.
library;

import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../state/docs.dart';
import '../state/issues.dart';
import '../state/navigation.dart';
import '../state/repositories.dart';
import '../state/terminal.dart';
import '../theme/gitdash_theme.dart';
import 'common.dart';
import 'doc_page.dart';
import 'icon.dart';
import 'inbox_page.dart';
import 'issues_page.dart';
import 'task_section_list.dart';

class MainPage extends SignalWidget {
  const MainPage({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = navigation.selected.value;
    final doc = docs.shown();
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
                      if (doc != null)
                        IconButton(Icons.chevronLeft, onPress: docs.close),
                      Expanded(
                        child: Label(
                          doc?.doc.name ?? nav.title,
                          size: TwText.xl,
                          weight: semibold,
                          height: 32,
                          maxLines: 1,
                        ),
                      ),
                      if (doc != null) ...[
                        if (docs.saving.value)
                          const Label(
                            'Committing...',
                            color: GD.mutedForeground,
                          )
                        else if (docs.dirty.value)
                          const Label('Unsaved', color: GD.mutedForeground),
                        IconButton(
                          docs.editing.value ? Icons.eye : Icons.edit,
                          onPress: docs.toggleEditing,
                        ),
                        Button(
                          'Save',
                          enabled: docs.dirty.value && !docs.saving.value,
                          onPress: docs.requestSave,
                        ),
                      ],
                      if (nav.repository != null && !terminals.open.value)
                        IconButton(Icons.panelBottom, onPress: terminals.show),
                      if (nav.repository != null && !docs.sidebarOpen.value)
                        IconButton(
                          Icons.panelRight,
                          onPress: () => docs.sidebarOpen.value = true,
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
                  child: doc != null
                      ? const DocPage()
                      : switch (nav) {
                          InboxNav() => const InboxPage(),
                          AssignedNav() => SingleChildScrollView(
                            padding: const EdgeInsets.only(
                              right: 32,
                              bottom: 32,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final (repo, items) in issues.assigned())
                                  TaskSectionList(name: repo, items: items),
                              ],
                            ),
                          ),
                          _ => switch (nav.repository) {
                            final repo? => IssuesPage(
                              repo,
                              key: ValueKey(repo),
                            ),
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
