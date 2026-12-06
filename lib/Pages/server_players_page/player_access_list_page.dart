part of '../server_players_page.dart';

class PlayerAccessListPage extends StatefulWidget {
  const PlayerAccessListPage({
    super.key,
    required this.mode,
    required this.serverPath,
    required this.serverManager,
  });

  final PlayerAccessMode mode;
  final String serverPath;
  final ServerManagerService serverManager;

  @override
  State<PlayerAccessListPage> createState() => _PlayerAccessListPageState();
}

class _PlayerAccessListPageState extends State<PlayerAccessListPage> {
  final TextEditingController _controller = TextEditingController();
  bool _isLoading = false;
  bool _isSending = false;
  List<String> _values = const <String>[];
  String? _message;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted || _isLoading) return;
    final BifrostServer? server = widget.serverManager.serverByPath(
      widget.serverPath,
    );
    if (server == null) {
      return;
    }
    setState(() => _isLoading = true);
    try {
      final Map<String, List<String>> lists = await widget.serverManager
          .readPlayerAccessLists(server);
      if (!mounted) {
        return;
      }
      setState(() {
        _values = lists[widget.mode.storageKey] ?? const <String>[];
        _isLoading = false;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _loadError = describeError(error);
      });
    }
  }

  Future<void> _modifyEntry(String value, bool isAdd) async {
    final BifrostServer? server = widget.serverManager.serverByPath(
      widget.serverPath,
    );
    if (server == null) {
      return;
    }

    setState(() {
      _isSending = true;
      _message = null;
    });

    try {
      String message;
      if (server.isOnline) {
        final String command = isAdd
            ? widget.mode.addCommand(value)
            : widget.mode.removeCommand(value);
        message = (await widget.serverManager.sendServerCommand(
          server: server,
          command: command,
        ))
            .message;
      } else if (isAdd) {
        // Throws with a readable message if the server is starting/stopping
        // or the player can't be resolved to a UUID.
        await widget.serverManager.addPlayerAccessEntryOffline(
          server: server,
          storageKey: widget.mode.storageKey,
          value: value,
        );
        message = 'Added $value.';
      } else {
        await widget.serverManager.removePlayerAccessEntryOffline(
          server: server,
          storageKey: widget.mode.storageKey,
          value: value,
        );
        message = 'Removed $value.';
      }
      if (!mounted) return;
      setState(() {
        _message = message.isEmpty ? null : message;
      });
    } on ServerStorageException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = describeError(error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
        await _load();
      }
    }
  }

  Future<void> _addEntry() async {
    final String value = _controller.text.trim();
    if (value.isEmpty) {
      return;
    }
    _controller.clear();
    await _modifyEntry(value, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.mode.title),
        actions: <Widget>[
          IconButton(
            onPressed: _isLoading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh list',
          ),
        ],
      ),
      body: ReadableWidth(child: _isLoading && _loadError == null && _values.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: <Widget>[
                if (_loadError case final String error) ...<Widget>[
                  InlineErrorPanel(
                    message: 'Couldn’t load ${widget.mode.title}. $error',
                    onRetry: _isLoading ? null : _load,
                  ),
                  const SizedBox(height: 10),
                ],
                if (_message != null) ...<Widget>[
                  _MessagePanel(message: _message!),
                  const SizedBox(height: 10),
                ],
                _Panel(
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          decoration: InputDecoration(
                            labelText: widget.mode.hint,
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          onSubmitted: (_) => _addEntry(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _isSending ? null : _addEntry,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                ),
                if (_values.isEmpty && _loadError == null)
                  _Panel(child: Text('No ${widget.mode.title} entries yet.'))
                else
                  for (final String value in _values)
                    _Panel(
                      child: Row(
                        children: <Widget>[
                          Icon(widget.mode.icon),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              value,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          IconButton(
                            onPressed: _isSending
                                ? null
                                : () => _modifyEntry(value, false),
                            icon: const Icon(Icons.delete_rounded),
                            tooltip: 'Remove $value',
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ],
                      ),
                    ),
              ],
            )),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: child,
    );
  }
}

class _MessagePanel extends StatelessWidget {
  const _MessagePanel({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(message, style: TextStyle(color: colors.onSurfaceVariant)),
    );
  }
}
