/// The terminal pane's shells, one a tab, each project with tabs of its own.
/// They live here, not in the pane, so hiding the pane or going to another
/// project leaves them running. Between runs each project's tabs are kept in
/// `terminals.json` beside [store]'s file: the folder each was in and its old
/// output, and the folder the project was last in, which a new tab starts in
/// when there is no tab to take it from. The shells themselves end with the
/// app.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_pty/flutter_pty.dart';
import 'package:signals/signals_flutter.dart';
import 'package:xterm/xterm.dart';

import 'navigation.dart';
import 'repositories.dart';
import 'store.dart' as store;
import 'terminal_history.dart';

const _file = 'terminals.json';

/// A running shell: what [Terminals] needs of a PTY.
abstract class Shell {
  /// Its process, to find the folder it is in.
  int? get pid;
  Stream<List<int>> get output;
  Future<void> get exited;
  void write(String data);
  void resize(int rows, int columns);
  void kill();
}

class _PtyShell implements Shell {
  _PtyShell(this._pty) {
    _pty.exitCode.then((_) => _exited = true);
  }

  /// The user's login shell, in `directory` if that is still there, else in
  /// their home folder.
  factory _PtyShell.start(String executable, String? directory) => _PtyShell(
    Pty.start(
      executable,
      // A login shell reads the profile: an app opened from the Dock has
      // only the system's PATH.
      arguments: const ['-l'],
      workingDirectory: directory != null && Directory(directory).existsSync()
          ? directory
          : Platform.environment['HOME'],
      environment: const {'COLORTERM': 'truecolor', 'TERM_PROGRAM': 'GitDash'},
    ),
  );

  final Pty _pty;
  bool _exited = false;

  @override
  int? get pid => _exited ? null : _pty.pid;

  @override
  Stream<List<int>> get output => _pty.output;

  @override
  Future<void> get exited => _pty.exitCode.then<void>((_) {});

  @override
  void write(String data) {
    if (!_exited) _pty.write(Uint8List.fromList(utf8.encode(data)));
  }

  @override
  void resize(int rows, int columns) {
    if (!_exited) _pty.resize(rows, columns);
  }

  @override
  void kill() {
    // An interactive shell ignores SIGTERM; this is what closing a terminal
    // window sends.
    if (!_exited) _pty.kill(ProcessSignal.sighup);
  }
}

String get _executable => Platform.environment['SHELL'] ?? '/bin/zsh';

/// Starts a tab's shell; tests put a fake here.
@visibleForTesting
Shell Function(String? directory) startShell = (directory) =>
    _PtyShell.start(_executable, directory);

/// The folder each of `pids` is in, those that can be told.
@visibleForTesting
Future<Map<int, String>> Function(List<int> pids) workingDirectories = _lsof;

Future<Map<int, String>> _lsof(List<int> pids) async {
  final result = await Process.run(
    '/usr/sbin/lsof',
    ['-a', '-d', 'cwd', '-Fn', '-p', pids.join(',')],
    // Else it escapes names that aren't ASCII.
    environment: const {'LC_ALL': 'en_US.UTF-8'},
    stdoutEncoding: utf8,
  );
  final directories = <int, String>{};
  int? pid;
  for (final line in const LineSplitter().convert(result.stdout as String)) {
    if (line.startsWith('p')) pid = int.tryParse(line.substring(1));
    if (line.startsWith('n') && pid != null) {
      directories[pid] = line.substring(1);
    }
  }
  return directories;
}

/// The name of the program running in the foreground of the shell `pid`,
/// if it isn't just waiting at its prompt.
@visibleForTesting
Future<String?> Function(int pid) runningProgram = _foreground;

Future<String?> _foreground(int pid) async {
  Future<String> ps(String column, int of) async {
    final result = await Process.run('/bin/ps', [
      '-o',
      '$column=',
      '-p',
      '$of',
    ], stdoutEncoding: utf8);
    return (result.stdout as String).trim();
  }

  // The process group that has the terminal; the shell's own at the prompt.
  final group = int.tryParse(await ps('tpgid', pid));
  if (group == null || group <= 0 || group == pid) return null;
  final name = (await ps('comm', group)).split('/').last;
  return name.isEmpty ? 'A program' : name;
}

/// xterm's mouse reports, with the wheel's fixed: xterm 4.0.0 reports
/// turning it up as button 68 and down as 69, which mean the wheel with
/// Shift held, so programs that take the mouse (Claude Code) don't scroll.
/// They are 64 and 65 (66 and 67 to the sides).
class _Mouse implements TerminalMouseHandler {
  const _Mouse();

  @override
  String? call(TerminalMouseEvent event) {
    final button = event.button;
    if (!button.isWheel) return defaultMouseHandler(event);
    // The wheel has no release to report.
    if (!event.state.mouseMode.reportScroll ||
        event.buttonState == TerminalMouseButtonState.up) {
      return null;
    }
    final id = button.id - 4;
    final x = event.position.x + 1;
    final y = event.position.y + 1;
    final mode = event.state.mouseReportMode;
    // A place past the most the encoding holds is sent as a null byte.
    String char(int value) =>
        value > (mode == MouseReportMode.normal ? 223 : 2015)
        ? '\x00'
        : String.fromCharCode(32 + value);
    return switch (mode) {
      MouseReportMode.sgr => '\x1b[<$id;$x;${y}M',
      MouseReportMode.urxvt => '\x1b[${32 + id};$x;${y}M',
      MouseReportMode.normal || MouseReportMode.utf =>
        '\x1b[M${String.fromCharCode(32 + id)}${char(x)}${char(y)}',
    };
  }
}

/// One tab: a shell and the screen it writes to.
class TerminalTab {
  TerminalTab._(
    this._shell, {
    this.directory,
    String history = '',
    required VoidCallback onChange,
  }) : title = signal(_executable.split('/').last) {
    // Before the new shell's own output.
    if (history.isNotEmpty) terminal.write('$history\r\n');
    terminal.onOutput = _shell.write;
    terminal.onResize = (width, height, _, _) => _shell.resize(height, width);
    terminal.onTitleChange = (name) {
      if (name.isNotEmpty) title.value = name;
    };
    // Decoded as a stream: a character can be split between two reads.
    // `bind`, not `transform`: the PTY's stream is one of `Uint8List`, which
    // `transform` rejects a decoder of `List<int>` for when it runs.
    _output = const Utf8Decoder(allowMalformed: true)
        .bind(_shell.output)
        .listen((text) {
          terminal.write(text);
          onChange();
        });
  }

  final Shell _shell;

  /// The folder its shell was last seen in.
  String? directory;
  late final StreamSubscription<String> _output;
  final terminal = Terminal(maxLines: 10000, mouseHandler: const _Mouse());
  final controller = TerminalController();
  final focus = FocusNode(debugLabel: 'terminal');

  /// The shell's name, or what the program running in it calls itself.
  final Signal<String> title;

  /// What closing it would end, if anything.
  Future<String?> running() async {
    final pid = _shell.pid;
    if (pid == null) return null;
    try {
      return await runningProgram(pid).timeout(const Duration(seconds: 2));
    } catch (e) {
      developer.log('terminal: no program: $e', name: 'gitdash');
      return null;
    }
  }

  /// Pastes `urls` at the prompt, spaced apart and not run, quoting those the
  /// shell would take apart.
  void pasteLinks(List<String> urls) {
    if (urls.isEmpty) return;
    terminal.paste('${urls.map(shellWord).join(' ')} ');
    focus.requestFocus();
  }

  void _dispose() {
    _output.cancel();
    _shell.kill();
    // After the frame that takes its view down, which still uses these.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      focus.dispose();
      controller.dispose();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }
}

/// `value` as one word of a shell command: as it is if the shell would read
/// it so, else in single quotes.
String shellWord(String value) => RegExp(r'^[\w@%+=:,./#-]+$').hasMatch(value)
    ? value
    : "'${value.replaceAll("'", r"'\''")}'";

final terminals = Terminals._();

/// One project's tabs.
class _Session {
  const _Session(this.projectId, this.tabs, this.selected);

  /// What it is kept under between runs; null until GitHub has made it.
  final String? projectId;
  final List<TerminalTab> tabs;
  final TerminalTab selected;
}

class Terminals {
  Terminals._() {
    // Going to a project with the pane open brings up its tabs; one that is
    // removed has its shells ended (and kept for adding it again).
    effect(() {
      final repo = navigation.selected.value.repository;
      final isOpen = open.value;
      final known = {for (final r in repositories.list.value) r.id};
      untracked(() {
        for (final gone in _sessions.peek().keys.toList()) {
          if (!known.contains(gone)) _end(gone);
        }
        error.value = null;
        if (isOpen && repo != null && known.contains(repo)) _ensure(repo);
      });
    });
  }

  /// Whether the pane is asked for; [shown] says whether it shows.
  final open = signal(false);
  final _sessions = signal<Map<RepoId, _Session>>(const {});

  /// Why the last shell didn't start.
  final error = signal<String?>(null);

  /// The pane shows on a project's page only.
  late final shown = computed(
    () => open.value && navigation.selected.value.repository != null,
  );

  /// The current project's tabs, and the one that shows.
  late final tabs = computed<List<TerminalTab>>(
    () => _current(_sessions.value)?.tabs ?? const [],
  );
  late final selected = computed<TerminalTab?>(
    () => _current(_sessions.value)?.selected,
  );

  _Session? _current(Map<RepoId, _Session> sessions) =>
      sessions[navigation.selected.value.repository];

  RepoId? get _repo => navigation.selected.peek().repository;

  /// How long after a change the tabs are saved, for a run that ends without
  /// quitting; null leaves it to quitting.
  @visibleForTesting
  Duration? autosave = const Duration(seconds: 5);
  Timer? _timer;

  /// What is kept of each project, by its project's id.
  late Map<String, dynamic> _saved = _load();

  /// Shows the pane with the current project's tabs and focuses it.
  void show() {
    final repo = _repo;
    if (repo == null) return;
    open.value = true;
    _ensure(repo);
    _focus();
  }

  void hide() => open.value = false;

  /// What Control-` does: shows the pane, or hides it.
  void toggle() {
    if (_repo == null) return;
    open.peek() ? hide() : show();
  }

  /// A new tab for the current project, in the folder its selected tab is in.
  Future<void> add() async {
    final repo = _repo;
    if (repo == null) return;
    final directory = await _directory(repo);
    _add(repo, directory: directory);
    if (repo == _repo) _focus();
  }

  /// The folder a new tab of `repo` starts in: the one its selected tab's
  /// shell is in now, else the one the project was last in.
  Future<String?> _directory(RepoId repo) async {
    if (_sessions.peek()[repo]?.selected case final tab?) {
      await _locate([tab]);
      if (tab.directory != null) return tab.directory;
    }
    return switch (_saved[_projectId(repo)]) {
      {'directory': final String directory} => directory,
      _ => null,
    };
  }

  void select(TerminalTab tab) {
    if (_owner(tab) case final repo?) {
      final session = _sessions.peek()[repo]!;
      _put(repo, _Session(session.projectId, session.tabs, tab));
      _changed();
      _focus();
    }
  }

  /// Ends `tab`'s shell; closing a project's last one hides the pane.
  void close(TerminalTab tab) {
    final repo = _owner(tab);
    if (repo == null) return;
    final session = _sessions.peek()[repo]!;
    final at = session.tabs.indexOf(tab);
    final rest = [...session.tabs]..removeAt(at);
    batch(() {
      if (rest.isEmpty) {
        _sessions.value = {..._sessions.peek()}..remove(repo);
        // Its tabs are forgotten; the folder it was in is kept.
        final project = _projectId(repo) ?? session.projectId;
        if (project != null) {
          final directory = tab.directory ?? _saved[project]?['directory'];
          if (directory == null) {
            _saved.remove(project);
          } else {
            _saved[project] = {'directory': directory};
          }
        }
        if (repo == _repo) open.value = false;
      } else {
        _put(
          repo,
          _Session(
            session.projectId,
            rest,
            session.selected == tab
                ? rest[at.clamp(0, rest.length - 1)]
                : session.selected,
          ),
        );
      }
    });
    tab._dispose();
    _write();
    if (shown.peek()) _focus();
  }

  /// Saves every project's tabs, with the folders their shells are in now.
  Future<void> save() async {
    await _locate([for (final s in _sessions.peek().values) ...s.tabs]);
    _write();
  }

  /// Notes the folder each of `tabs`' shells is in now, those that can be
  /// told.
  Future<void> _locate(List<TerminalTab> tabs) async {
    final pids = [for (final tab in tabs) ?tab._shell.pid];
    if (pids.isEmpty) return;
    try {
      final found = await workingDirectories(pids)
          .timeout(const Duration(seconds: 2));
      for (final tab in tabs) {
        tab.directory = found[tab._shell.pid] ?? tab.directory;
      }
    } catch (e) {
      developer.log('terminal: no folders: $e', name: 'gitdash');
    }
  }

  /// Gives `repo` its tabs, if it has none: those saved, or a new one.
  void _ensure(RepoId repo) {
    if (_sessions.peek().containsKey(repo)) return;
    final saved = _saved[_projectId(repo)];
    if (saved case {'tabs': final List<dynamic> kept} when kept.isNotEmpty) {
      for (final tab in kept) {
        if (tab is Map) {
          _add(
            repo,
            directory: tab['directory'] as String?,
            history: tab['history'] as String? ?? '',
          );
        }
      }
      final session = _sessions.peek()[repo];
      if (session != null) {
        final at = saved['selected'] as int? ?? 0;
        _put(
          repo,
          _Session(
            session.projectId,
            session.tabs,
            session.tabs[at.clamp(0, session.tabs.length - 1)],
          ),
        );
      }
    } else {
      _add(
        repo,
        directory: switch (saved) {
          {'directory': final String directory} => directory,
          _ => null,
        },
      );
    }
  }

  void _add(RepoId repo, {String? directory, String history = ''}) {
    final TerminalTab tab;
    try {
      tab = TerminalTab._(
        startShell(directory),
        directory: directory,
        history: history,
        onChange: _changed,
      );
    } catch (e) {
      error.value = "Couldn't start the shell: $e";
      return;
    }
    final session = _sessions.peek()[repo];
    batch(() {
      error.value = null;
      _put(repo, _Session(_projectId(repo), [...?session?.tabs, tab], tab));
    });
    // `exit` closes its tab.
    tab._shell.exited.then((_) => close(tab));
    _changed();
  }

  void _put(RepoId repo, _Session session) =>
      _sessions.value = {..._sessions.peek(), repo: session};

  RepoId? _owner(TerminalTab tab) {
    for (final MapEntry(:key, :value) in _sessions.peek().entries) {
      if (value.tabs.contains(tab)) return key;
    }
    return null;
  }

  String? _projectId(RepoId repo) => repositories.find(repo)?.projectId;

  /// Saves `repo`'s tabs and ends their shells.
  void _end(RepoId repo) {
    final session = _sessions.peek()[repo];
    if (session == null) return;
    _write();
    _sessions.value = {..._sessions.peek()}..remove(repo);
    for (final tab in session.tabs) {
      tab._dispose();
    }
  }

  void _changed() {
    final after = autosave;
    if (after == null) return;
    _timer ??= Timer(after, () {
      _timer = null;
      save();
    });
  }

  Map<String, dynamic> _load() {
    final file = store.dataFile(_file);
    if (file == null || !file.existsSync()) return {};
    try {
      return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    } catch (e) {
      developer.log('terminal: ${file.path}: $e', name: 'gitdash');
      return {};
    }
  }

  /// Writes what is kept: the open projects' tabs as they are, the others'
  /// as they were.
  void _write() {
    final file = store.dataFile(_file);
    if (file == null) return;
    for (final MapEntry(key: repo, value: session)
        in _sessions.peek().entries) {
      final project = _projectId(repo) ?? session.projectId;
      if (project == null) continue;
      _saved[project] = {
        'directory':
            session.selected.directory ?? _saved[project]?['directory'],
        'selected': session.tabs.indexOf(session.selected),
        'tabs': [
          for (final tab in session.tabs)
            {
              'directory': tab.directory,
              'history': terminalHistory(tab.terminal),
            },
        ],
      };
    }
    try {
      file.parent.createSync(recursive: true);
      final temporary = File('${file.path}.tmp')
        ..writeAsStringSync(jsonEncode(_saved));
      temporary.renameSync(file.path);
    } catch (e) {
      developer.log('terminal: could not save: $e', name: 'gitdash');
    }
  }

  /// Focuses the selected tab once its view is up.
  void _focus() {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => selected.peek()?.focus.requestFocus(),
    );
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Ends every shell, saving nothing, and forgets what was loaded: as at the
  /// app's start.
  @visibleForTesting
  void reset() {
    _timer?.cancel();
    _timer = null;
    final live = [for (final s in _sessions.peek().values) ...s.tabs];
    batch(() {
      open.value = false;
      _sessions.value = const {};
      error.value = null;
    });
    for (final tab in live) {
      tab._dispose();
    }
    _saved = _load();
  }
}
