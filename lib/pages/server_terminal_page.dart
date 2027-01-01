import 'package:bifrost/components/expressive_motion.dart';
import 'package:bifrost/components/readable_width.dart';
import 'package:bifrost/components/action_result_snack_bar.dart';
import 'package:bifrost/models/action_result.dart';
import 'package:bifrost/components/server_navigation_drawer.dart';
import 'package:bifrost/models/bifrost_server.dart';
import 'package:bifrost/services/server/console_parser.dart';
import 'package:bifrost/services/server_manager_service.dart';
import 'package:bifrost/components/material_compat.dart';
import 'package:bifrost/utils/settings_repository.dart';
import 'package:flutter/services.dart';

class TerminalPage extends StatefulWidget {
  const TerminalPage({
    super.key,
    required this.serverPath,
    required this.serverManager,
  });

  final String serverPath;
  final ServerManagerService serverManager;

  @override
  State<TerminalPage> createState() => _TerminalPageState();
}

/// A one-tap command. [runsImmediately] false means the text is put in the
/// input so the user can finish it (for example a player name).
class _QuickCommand {
  const _QuickCommand(this.label, this.command, {this.runsImmediately = true});

  final String label;
  final String command;
  final bool runsImmediately;
}

const List<_QuickCommand> _quickCommands = <_QuickCommand>[
  _QuickCommand('list', 'list'),
  _QuickCommand('save-all', 'save-all'),
  _QuickCommand('day', 'time set day'),
  _QuickCommand('clear weather', 'weather clear'),
  _QuickCommand('say …', 'say ', runsImmediately: false),
  _QuickCommand('op …', 'op ', runsImmediately: false),
  _QuickCommand('whitelist add …', 'whitelist add ', runsImmediately: false),
  _QuickCommand('kick …', 'kick ', runsImmediately: false),
];

// Console palette (GitHub dark), readable on the fixed dark console background.
const Color _consoleBackground = Color(0xFF0D1117);
const Color _consoleText = Color(0xFFE6EDF3);
const Color _consoleDim = Color(0xFF8B949E);
const Color _consoleWarn = Color(0xFFE3B341);
const Color _consoleError = Color(0xFFFF7B72);

class _TerminalPageState extends State<TerminalPage> {
  final TextEditingController _commandController = TextEditingController();
  final TextEditingController _filterController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _commandFocus = FocusNode();
  bool _showFilter = false;
  bool _showJumpToLatest = false;
  int _unreadLines = 0;
  late ({int generation, int lines}) _seenConsole;

  @override
  void initState() {
    super.initState();
    _seenConsole = widget.serverManager.consoleCursorFor(widget.serverPath);
    widget.serverManager.addListener(_refresh);
    _scrollController.addListener(_onScroll);
    // Fetches status and console once, and resumes ServerManagerService's
    // monitor if the server is active. The monitor then streams new output.
    widget.serverManager.refreshServerStatusFor(widget.serverPath);
  }

  @override
  void didUpdateWidget(TerminalPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serverManager != widget.serverManager ||
        oldWidget.serverPath != widget.serverPath) {
      oldWidget.serverManager.removeListener(_refresh);
      widget.serverManager.addListener(_refresh);
      _seenConsole = widget.serverManager.consoleCursorFor(widget.serverPath);
      _unreadLines = 0;
      widget.serverManager.refreshServerStatusFor(widget.serverPath);
    }
  }

  void _refresh() {
    if (mounted) {
      final cursor = widget.serverManager.consoleCursorFor(widget.serverPath);
      setState(() {
        if (!_showJumpToLatest || cursor.generation != _seenConsole.generation) {
          _seenConsole = cursor;
        }
        _unreadLines = cursor.lines - _seenConsole.lines;
      });
    }
  }

  /// The console list is reversed (offset 0 = newest line), so any offset
  /// means the user has scrolled up to read older output.
  void _onScroll() {
    final bool show =
        _scrollController.hasClients && _scrollController.offset > 12;
    if (show != _showJumpToLatest) {
      setState(() {
        _showJumpToLatest = show;
        _seenConsole = widget.serverManager.consoleCursorFor(widget.serverPath);
        _unreadLines = 0;
      });
    }
  }

  void _jumpToLatest() {
    if (!_scrollController.hasClients) {
      return;
    }
    final bool reduceMotion =
        AppSettings.disableAnimations || MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _scrollController.jumpTo(0);
    } else {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: ExpressiveMotion.defaultEffects,
      );
    }
  }

  Widget _jumpToLivePill(BuildContext context) {
    final Widget? pill = _showJumpToLatest
        ? FilledButton.tonalIcon(
            onPressed: _jumpToLatest,
            icon: const Icon(Icons.arrow_downward_rounded),
            label: Text(
              _unreadLines == 0
                  ? 'Jump to live'
                  : 'Jump to live · $_unreadLines new',
            ),
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          )
        : null;
    final bool reduceMotion =
        AppSettings.disableAnimations || MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) return pill ?? const SizedBox.shrink();

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 150),
      switchInCurve: ExpressiveMotion.fastEffects,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
        alignment: AlignmentDirectional.bottomEnd,
        children: <Widget>[
          for (final Widget outgoing in previous)
            ExcludeSemantics(child: IgnorePointer(child: outgoing)),
          ?current,
        ],
      ),
      transitionBuilder: (Widget child, Animation<double> animation) =>
          FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              alignment: AlignmentDirectional.bottomEnd.resolve(
                Directionality.of(context),
              ),
              scale: Tween<double>(begin: 0.82, end: 1).animate(animation),
              child: child,
            ),
          ),
      child: pill,
    );
  }

  /// Back to this server's dashboard, which is always underneath sections.
  void _goHome() {
    Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    _commandController.dispose();
    _filterController.dispose();
    _scrollController.dispose();
    _commandFocus.dispose();
    widget.serverManager.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _sendCommand(BifrostServer server, [String? override]) async {
    final String command = (override ?? _commandController.text).trim();
    if (command.isEmpty) {
      return;
    }

    final ActionResult result = await widget.serverManager.sendServerCommand(
      server: server,
      command: command,
    );
    if (!mounted) {
      return;
    }
    // Keep what was typed if sending failed, so it can be retried.
    if (result.isSuccess && override == null) {
      _commandController.clear();
    }
    showActionResult(context, result);
  }

  void _useQuickCommand(BifrostServer server, _QuickCommand quick) {
    if (quick.runsImmediately) {
      _sendCommand(server, quick.command);
      return;
    }
    _fillCommand(quick.command);
  }

  void _fillCommand(String text) {
    _commandController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _commandFocus.requestFocus();
  }

  Future<void> _copyLog(List<String> lines) async {
    await Clipboard.setData(ClipboardData(text: lines.join('\n')));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Copied ${lines.length} lines to the clipboard.')),
      );
  }

  Future<void> _showHistory(BifrostServer server) async {
    final List<String> history =
        widget.serverManager.commandHistoryFor(server.path);
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) {
        if (history.isEmpty) {
          return const Padding(
            padding: EdgeInsets.fromLTRB(24, 8, 24, 32),
            child: Text('Commands you send appear here.'),
          );
        }
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: <Widget>[
              for (final String command in history)
                ListTile(
                  leading: const Icon(Icons.history_rounded),
                  title: Text(
                    command,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                  onTap: () => Navigator.of(context).pop(command),
                ),
            ],
          ),
        );
      },
    );
    if (picked != null && mounted) {
      _fillCommand(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final BifrostServer? server = widget.serverManager.serverByPath(
      widget.serverPath,
    );

    if (server == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Terminal')),
        body: ReadableWidth(child: const Center(child: Text('Server no longer exists.'))),
      );
    }

    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final List<String> allLines = ConsoleParser.displayLines(
      widget.serverManager.consoleOutputFor(server.path),
    );
    final String filter = _filterController.text.trim().toLowerCase();
    final List<String> lines = filter.isEmpty
        ? allLines
        : allLines
            .where((String line) => line.toLowerCase().contains(filter))
            .toList();

    return Scaffold(
      endDrawer: ServerNavigationDrawer(
        server: server,
        selectedIndex: ServerDrawerIndex.terminal,
        serverManager: widget.serverManager,
      ),
      appBar: AppBar(
        leading: IconButton(
          onPressed: _goHome,
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back to server dashboard',
        ),
        title: Text('${server.name} Terminal'),
        actions: <Widget>[
          IconButton(
            onPressed: () => setState(() {
              _showFilter = !_showFilter;
              if (!_showFilter) {
                _filterController.clear();
              }
            }),
            icon: Icon(_showFilter ? Icons.search_off_rounded : Icons.search_rounded),
            tooltip: _showFilter ? 'Hide filter' : 'Filter log',
          ),
          IconButton(
            onPressed: allLines.isEmpty ? null : () => _copyLog(lines),
            icon: const Icon(Icons.copy_all_rounded),
            tooltip: 'Copy log',
          ),
          Builder(
            builder: (BuildContext context) {
              return IconButton(
                onPressed: () {
                  Scaffold.of(context).openEndDrawer();
                },
                icon: const Icon(Icons.menu_rounded),
                tooltip: 'Server menu',
              );
            },
          ),
        ],
      ),
      body: ReadableWidth(child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                _TerminalBadge(label: server.status, isOnline: server.isOnline),
                _TerminalBadge(label: server.consoleLabel),
              ],
            ),
            if (_showFilter) ...<Widget>[
              const SizedBox(height: 10),
              TextField(
                controller: _filterController,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.filter_list_rounded),
                  hintText: 'Show only lines containing…',
                  helperText: filter.isEmpty
                      ? null
                      : '${lines.length} of ${allLines.length} lines',
                ),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: Semantics(
                container: true,
                label: 'Server console, ${lines.length} lines',
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  curve: ExpressiveMotion.defaultEffects,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: _consoleBackground,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: server.isOnline
                          ? colors.primary.withValues(alpha: 0.5)
                          : colors.outlineVariant,
                      width: server.isOnline ? 1.5 : 1.0,
                    ),
                    boxShadow: server.isOnline
                        ? <BoxShadow>[
                            BoxShadow(
                              color: colors.primary.withValues(alpha: 0.12),
                              blurRadius: 16,
                              spreadRadius: 2,
                            ),
                          ]
                        : null,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Stack(
                      children: <Widget>[
                        Positioned.fill(
                          child: SingleChildScrollView(
                            controller: _scrollController,
                            reverse: true,
                            padding: const EdgeInsets.all(14),
                            child: SelectableText.rich(
                              _consoleSpan(server, allLines, lines, filter, theme),
                            ),
                          ),
                        ),
                        PositionedDirectional(
                          start: 10,
                          end: 10,
                          bottom: 10,
                          child: Align(
                            alignment: AlignmentDirectional.bottomEnd,
                            child: _jumpToLivePill(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 26 + MediaQuery.textScalerOf(context).scale(14),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _quickCommands.length + 1,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(width: 8),
                itemBuilder: (BuildContext context, int index) {
                  if (index == 0) {
                    return ActionChip(
                      avatar: const Icon(Icons.history_rounded, size: 18),
                      label: const Text('History'),
                      onPressed: () => _showHistory(server),
                    );
                  }
                  final _QuickCommand quick = _quickCommands[index - 1];
                  return ActionChip(
                    label: Text(quick.label),
                    tooltip: quick.runsImmediately
                        ? 'Run /${quick.command}'
                        : 'Type /${quick.command.trim()} …',
                    onPressed: server.isOnline
                        ? () => _useQuickCommand(server, quick)
                        : null,
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              curve: ExpressiveMotion.defaultEffects,
              opacity: server.isOnline ? 1.0 : 0.5,
              child: TextField(
                controller: _commandController,
                focusNode: _commandFocus,
                enabled: server.isOnline,
                textInputAction: TextInputAction.send,
                autocorrect: false,
                enableSuggestions: false,
                onSubmitted: server.isOnline
                    ? (_) {
                        _sendCommand(server);
                      }
                    : null,
                decoration: InputDecoration(
                  prefixIcon: Icon(
                    Icons.chevron_right_rounded,
                    color: server.isOnline ? colors.primary : null,
                  ),
                  hintText: server.isOnline
                      ? 'Type a Minecraft command, e.g. say hello'
                      : 'Start the server to use terminal commands.',
                  suffixIcon: _SendButton(
                    enabled: server.isOnline,
                    onPressed: () => _sendCommand(server),
                  ),
                ),
              ),
            ),
          ],
        ),
      )),
    );
  }

  /// Console text as one span per line, coloured by severity.
  TextSpan _consoleSpan(
    BifrostServer server,
    List<String> allLines,
    List<String> lines,
    String filter,
    ThemeData theme,
  ) {
    final TextStyle base = (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
      color: _consoleText,
      fontFamily: 'monospace',
      height: 1.3,
    );

    if (allLines.isEmpty) {
      final String message = server.runtimeMessage?.trim().isNotEmpty == true
          ? server.runtimeMessage!.trim()
          : 'No console output captured yet.';
      return TextSpan(
        style: base.copyWith(color: _consoleDim),
        text: <String>[
          'Bifrost terminal',
          'Server: ${server.name}',
          'Type: ${server.type}',
          'Version: ${server.version}',
          'Status: ${server.status}',
          '',
          message,
          '',
          'Waiting for JVM console output.',
        ].join('\n'),
      );
    }
    if (lines.isEmpty) {
      return TextSpan(
        style: base.copyWith(color: _consoleDim),
        text: 'No lines contain "$filter".',
      );
    }

    return TextSpan(
      style: base,
      children: <TextSpan>[
        for (int i = 0; i < lines.length; i++)
          TextSpan(
            text: i == lines.length - 1 ? lines[i] : '${lines[i]}\n',
            style: switch (ConsoleParser.levelOf(lines[i])) {
              ConsoleLineLevel.error => const TextStyle(color: _consoleError),
              ConsoleLineLevel.warn => const TextStyle(color: _consoleWarn),
              ConsoleLineLevel.info => null,
            },
          ),
      ],
    );
  }
}

class _SendButton extends StatefulWidget {
  const _SendButton({
    required this.enabled,
    required this.onPressed,
  });

  final bool enabled;
  final VoidCallback onPressed;

  @override
  State<_SendButton> createState() => _SendButtonState();
}

class _SendButtonState extends State<_SendButton> {
  double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _scale,
      duration: const Duration(milliseconds: 350),
      curve: ExpressiveMotion.fastSpatial,
      child: IconButton(
        onPressed: widget.enabled
            ? () {
                setState(() => _scale = 0.85);
                Future<void>.delayed(const Duration(milliseconds: 150), () {
                  if (mounted) {
                    setState(() => _scale = 1.0);
                  }
                });
                widget.onPressed();
              }
            : null,
        icon: const Icon(Icons.send_rounded),
        tooltip: 'Send command',
      ),
    );
  }
}

class _TerminalBadge extends StatelessWidget {
  const _TerminalBadge({
    required this.label,
    this.isOnline = false,
  });

  final String label;
  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: ExpressiveMotion.defaultEffects,
      decoration: BoxDecoration(
        color: isOnline
            ? colors.primaryContainer
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: isOnline
                ? colors.onPrimaryContainer
                : colors.onSurfaceVariant,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
