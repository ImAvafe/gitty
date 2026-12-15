/// Figma "Interface": the sidebar beside the page, and the modals over
/// them. The sidebar's edge drags to resize it; its toggle hides it.
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

import '../state/issue_view.dart';
import '../state/navigation.dart';
import '../state/repositories.dart';
import '../state/search.dart';
import '../theme/gitdash_theme.dart';
import 'add_repository_modal.dart';
import 'issue_modal.dart';
import 'page.dart';
import 'search_modal.dart';
import 'selection.dart';
import 'sidebar.dart';

/// The sidebar's width in Figma, and the range a drag keeps it in.
const _sidebarWidth = 256.0;
const _sidebarMin = 200.0;
const _sidebarMax = 400.0;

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
  /// keyboard focus is; the key goes on, so fields and modals still get
  /// it. Command-K toggles search, also from inside a field.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      selection.clear();
      return false;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyK &&
        HardwareKeyboard.instance.isMetaPressed) {
      _toggleSearch();
      return true;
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
                  builder: (context) => Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (navigation.sidebarOpen.value) ...[
                        SizedBox(
                          width: _sidebarWidthSignal.value,
                          child: const Sidebar(),
                        ),
                        _ResizeHandle(
                          onDrag: (dx) => _sidebarWidthSignal.value =
                              (_sidebarWidthSignal.peek() + dx).clamp(
                                _sidebarMin,
                                _sidebarMax,
                              ),
                        ),
                      ],
                      const Expanded(child: MainPage()),
                    ],
                  ),
                ),
              ),
              SignalBuilder(
                builder: (context) => Stack(
                  children: [
                    if (search.open.value)
                      const Positioned.fill(child: SearchModal()),
                    if (repositories.pickerOpen.value)
                      const Positioned.fill(child: AddRepositoryModal()),
                    if (issueView.open.value != null)
                      const Positioned.fill(child: IssueModal()),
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

/// The sidebar's edge: a 1pt line, the border's color on hover and the
/// ring's while dragged; it takes a few points either side for the mouse.
class _ResizeHandle extends StatefulWidget {
  const _ResizeHandle({required this.onDrag});

  final ValueChanged<double> onDrag;

  @override
  State<_ResizeHandle> createState() => _ResizeHandleState();
}

class _ResizeHandleState extends State<_ResizeHandle> {
  bool _hovered = false;
  bool _active = false;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 1,
    child: OverflowBox(
      maxWidth: 9,
      child: MouseRegion(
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
      ),
    ),
  );
}
