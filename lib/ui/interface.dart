/// Figma "Interface": the sidebar beside the page, and the modals over
/// them. A sidebar's edge drags to resize it; its toggle hides it.
library;

import 'package:code_forge/code_forge.dart' show CodeForge;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../state/docs.dart';
import '../state/issue_view.dart';
import '../state/issues.dart';
import '../state/navigation.dart';
import '../state/repositories.dart';
import '../state/search.dart';
import '../theme/gitdash_theme.dart';
import 'add_repository_modal.dart';
import 'commit_modal.dart';
import 'confirm_modal.dart';
import 'name_modal.dart';
import 'docs_sidebar.dart';
import 'issue_modal.dart';
import 'menu.dart';
import 'task_modal.dart';
import 'page.dart';
import 'search_modal.dart';
import 'selection.dart';
import 'sidebar.dart';
import 'task.dart' show copyTaskLinks;

/// The sidebar's width in Figma, and the range a drag keeps it, and the docs
/// sidebar, in.
const _sidebarWidth = 256.0;
const _sidebarMin = 200.0;
const _sidebarMax = 400.0;

/// Whether the keyboard focus is in a text field or a Markdown box, which
/// take Command-C for their own text.
bool _typing() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  return context.widget is EditableText ||
      context.findAncestorStateOfType<EditableTextState>() != null ||
      context.findAncestorWidgetOfExactType<CodeForge>() != null;
}

/// Whether Escape closes the open doc: nothing over it takes the key (a
/// modal, a menu, a field; the doc's own editor does not count).
bool _docTakesEscape() {
  if (untracked(docs.shown) == null) return false;
  if (search.open.peek() ||
      repositories.pickerOpen.peek() ||
      issueView.open.peek() != null ||
      taskRequest.peek() != null ||
      docs.pendingCommit.peek() != null ||
      nameRequest.peek() != null ||
      confirmation.peek() != null ||
      menuHasFocus()) {
    return false;
  }
  final context = FocusManager.instance.primaryFocus?.context;
  return context == null ||
      (context.widget is! EditableText &&
          context.findAncestorStateOfType<EditableTextState>() == null);
}

/// Command-K toggles the search modal.
void _toggleSearch() {
  if (search.open.peek()) {
    search.close();
  } else {
    search.show();
  }
}

class Interface extends StatefulWidget {
  const Interface({super.key});

  @override
  State<Interface> createState() => _InterfaceState();
}

class _InterfaceState extends State<Interface> {
  final _sidebarWidthSignal = signal(_sidebarWidth);
  final _docsWidthSignal = signal(docsSidebarWidth);

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  /// Escape lets go of the tasks picked with Command-click, wherever the
  /// keyboard focus is, and closes the open doc ([_docTakesEscape]); the key goes on, so fields and modals still get
  /// it. Command-K toggles search and Command-N opens
  /// a new task, also from inside a field. Command-C
  /// (or Control-C) outside a field copies the links of the picked tasks,
  /// or of the one under the pointer. Command-Z outside a field undoes the
  /// last board move or rename; Command-Shift-Z redoes it. Command-S
  /// saves the open doc (asking for a commit message), also from inside it;
  /// Command-E switches it between rendered and its source.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      selection.clear();
      if (_docTakesEscape()) docs.close();
      return false;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyK &&
        HardwareKeyboard.instance.isMetaPressed) {
      _toggleSearch();
      return true;
    }
    final keyboard = HardwareKeyboard.instance;
    if (event.logicalKey == LogicalKeyboardKey.keyN &&
        keyboard.isMetaPressed &&
        !keyboard.isShiftPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isControlPressed) {
      // One already open keeps what was typed in it.
      if (taskRequest.peek() == null) {
        search.close();
        newTask();
      }
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyS &&
        keyboard.isMetaPressed &&
        !keyboard.isShiftPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isControlPressed &&
        untracked(docs.shown) != null) {
      docs.requestSave();
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyE &&
        keyboard.isMetaPressed &&
        !keyboard.isShiftPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isControlPressed) {
      return docs.toggleEditing();
    }
    if (event.logicalKey == LogicalKeyboardKey.keyC &&
        (keyboard.isMetaPressed || keyboard.isControlPressed) &&
        !keyboard.isShiftPressed &&
        !keyboard.isAltPressed &&
        !_typing()) {
      return copyTaskLinks();
    }
    if (event.logicalKey == LogicalKeyboardKey.keyZ &&
        keyboard.isMetaPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isControlPressed &&
        !_typing()) {
      return keyboard.isShiftPressed ? issues.redo() : issues.undo();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Listener(
    // A press on nothing that takes presses (off the tasks) lets go of them
    // too; one on a task picks it again right after.
    behavior: HitTestBehavior.translucent,
    child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: selection.clear,
      child: Box(
        style: BoxStyler().color(GD.background()),
        child: DefaultTextStyle(
          style: TextStyle(color: GD.foreground.resolve(context)),
          child: Stack(
            children: [
              Positioned.fill(
                child: SignalBuilder(
                  builder: (context) {
                    final open = navigation.sidebarOpen.value;
                    final width = _sidebarWidthSignal.value;
                    final docsWidth = _docsWidthSignal.value;
                    final repo = navigation.selected.value.repository;
                    final docsOpen = repo != null && docs.sidebarOpen.value;
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (open) ...[
                                SizedBox(width: width, child: const Sidebar()),
                                // The edge's line, drawn by the handle.
                                const SizedBox(width: 1),
                              ],
                              const Expanded(child: MainPage()),
                              if (docsOpen) ...[
                                const SizedBox(width: 1),
                                SizedBox(
                                  width: docsWidth,
                                  child: DocsSidebar(repo, key: ValueKey(repo)),
                                ),
                              ],
                            ],
                          ),
                        ),
                        // Over the sidebars and the page, so the mouse finds
                        // them a few points either side of the line.
                        if (open)
                          Positioned(
                            top: 0,
                            bottom: 0,
                            left: width + 0.5 - _handleWidth / 2,
                            width: _handleWidth,
                            child: _ResizeHandle(
                              key: const ValueKey('sidebar-resize'),
                              onDrag: (dx) => _sidebarWidthSignal.value =
                                  (_sidebarWidthSignal.peek() + dx).clamp(
                                    _sidebarMin,
                                    _sidebarMax,
                                  ),
                            ),
                          ),
                        if (docsOpen)
                          Positioned(
                            top: 0,
                            bottom: 0,
                            right: docsWidth + 0.5 - _handleWidth / 2,
                            width: _handleWidth,
                            child: _ResizeHandle(
                              key: const ValueKey('docs-resize'),
                              // Dragging left widens it.
                              onDrag: (dx) => _docsWidthSignal.value =
                                  (_docsWidthSignal.peek() - dx).clamp(
                                    _sidebarMin,
                                    _sidebarMax,
                                  ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              SignalBuilder(
                builder: (context) => Stack(
                  children: [
                    if (taskRequest.value != null)
                      const Positioned.fill(child: TaskModal()),
                    if (search.open.value)
                      const Positioned.fill(child: SearchModal()),
                    if (repositories.pickerOpen.value)
                      const Positioned.fill(child: AddRepositoryModal()),
                    if (issueView.open.value != null)
                      const Positioned.fill(child: IssueModal()),
                    if (docs.pendingCommit.value != null)
                      const Positioned.fill(child: CommitModal()),
                    // Over the modal it was asked from.
                    if (nameRequest.value != null)
                      const Positioned.fill(child: NameModal()),
                    if (confirmation.value != null)
                      const Positioned.fill(child: ConfirmModal()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// How wide a sidebar's edge is for the mouse.
const _handleWidth = 13.0;

/// A sidebar's edge: a 1pt line, the border's color on hover and the
/// ring's while dragged, in a strip [_handleWidth] wide that takes the
/// mouse.
class _ResizeHandle extends StatefulWidget {
  const _ResizeHandle({super.key, required this.onDrag});

  final ValueChanged<double> onDrag;

  @override
  State<_ResizeHandle> createState() => _ResizeHandleState();
}

class _ResizeHandleState extends State<_ResizeHandle> {
  bool _hovered = false;
  bool _active = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.resizeColumn,
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onHorizontalDragStart: (_) => setState(() => _active = true),
      onHorizontalDragUpdate: (d) => widget.onDrag(d.delta.dx),
      onHorizontalDragEnd: (_) => setState(() => _active = false),
      child: Center(
        child: Box(
          style: BoxStyler()
              .width(1)
              .height(double.infinity)
              .color(
                _active
                    ? GD.ring()
                    : _hovered
                    ? GD.border()
                    : const Color(0x00000000),
              ),
        ),
      ),
    ),
  );
}
