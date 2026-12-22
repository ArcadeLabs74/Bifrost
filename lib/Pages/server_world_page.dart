import 'package:bifrost/Components/expressive_motion.dart';
import 'package:bifrost/Components/readable_width.dart';
import 'package:bifrost/Components/inline_error_panel.dart';
import 'package:bifrost/Components/responsive_tile_group.dart';
import 'package:bifrost/Components/action_result_snack_bar.dart';
import 'package:bifrost/Models/action_result.dart';
import 'package:bifrost/Utils/error_text.dart';
import 'package:bifrost/Components/server_navigation_drawer.dart';
import 'package:bifrost/Models/bifrost_server.dart';
import 'package:bifrost/Pages/google_drive_sync_page.dart';
import 'package:bifrost/Pages/world_options_page.dart';

import 'package:bifrost/Services/file_manager_service.dart';
import 'package:bifrost/Services/server_manager_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:bifrost/Components/material_compat.dart';
import 'package:bifrost/Services/google_drive_sync_service.dart';
import 'package:bifrost/Services/discord_webhook_service.dart';
import 'package:bifrost/Utils/settings_repository.dart';

part 'server_world_page/world_widgets.dart';

class WorldPage extends StatefulWidget {
  const WorldPage({
    super.key,
    required this.serverPath,
    required this.serverManager,
  });

  final String serverPath;
  final ServerManagerService serverManager;

  @override
  State<WorldPage> createState() => _WorldPageState();
}

class _WorldPageState extends State<WorldPage> {
  static const FileManagerService _fileManagerService = FileManagerService();
  final TextEditingController _discordWebhookController = TextEditingController();
  final TextEditingController _discordCreatorController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isBusy = false;
  String? _message;
  ({String message, VoidCallback retry, bool requiresStopped})? _worldFailure;
  String? _worldPath;
  bool _discordEnabled = false;
  bool _discordNotifyOnStart = true;
  bool _discordNotifyOnStop = true;
  bool _discordNotifyOnSync = true;
  bool _isDiscordTesting = false;

  bool _canChangeWorld(BifrostServer server) =>
      server.phase.canChangeFiles && !server.isTestingRuntime;

  @override
  void initState() {
    super.initState();
    widget.serverManager.addListener(_refresh);
    _loadWorldPath();
    _loadDiscordSettings();
  }

  void _refresh() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadWorldPath() async {
    final BifrostServer? server = widget.serverManager.serverByPath(widget.serverPath);
    if (server == null) {
      return;
    }
    final String path = await widget.serverManager.resolveWorldDirectoryPath(server);
    if (!mounted) {
      return;
    }
    setState(() {
      _worldPath = path;
    });
  }

  @override
  void dispose() {
    _discordWebhookController.dispose();
    _discordCreatorController.dispose();
    _scrollController.dispose();
    widget.serverManager.removeListener(_refresh);
    super.dispose();
  }

  /// Back to this server's dashboard, which is always underneath sections.
  void _goHome() {
    Navigator.of(context).maybePop();
  }

  Future<void> _loadDiscordSettings() async {
    final BifrostServer? server = widget.serverManager.serverByPath(widget.serverPath);
    if (server == null) return;

    try {
      final String defaultCreator = GoogleDriveSyncService.instance.currentUser?.displayName ?? 'Host';
      final ServerDiscordSettings settings =
          await const SettingsRepository().loadServerDiscordSettings(server.path);

      if (!mounted) {
        return;
      }
      setState(() {
        _discordWebhookController.text = settings.webhookUrl;
        _discordCreatorController.text =
            settings.creatorName.isEmpty || settings.creatorName == 'Host'
                ? defaultCreator
                : settings.creatorName;
        _discordEnabled = settings.enabled;
        _discordNotifyOnStart = settings.notifyOnStart;
        _discordNotifyOnStop = settings.notifyOnStop;
        _discordNotifyOnSync = settings.notifyOnSync;
      });
    } catch (e) {
      // SharedPreferences failure or missing data - defaults will be used.
      debugPrint('Failed to load Discord settings: $e');
    }
  }

  Future<void> _saveDiscordSettings() async {
    final BifrostServer? server = widget.serverManager.serverByPath(widget.serverPath);
    if (server == null) return;

    await const SettingsRepository().saveServerDiscordSettings(
      server.path,
      ServerDiscordSettings(
        enabled: _discordEnabled,
        webhookUrl: _discordWebhookController.text.trim(),
        creatorName: _discordCreatorController.text.trim(),
        notifyOnStart: _discordNotifyOnStart,
        notifyOnStop: _discordNotifyOnStop,
        notifyOnSync: _discordNotifyOnSync,
      ),
    );
  }

  Future<void> _sendTestDiscordMessage(BifrostServer server) async {
    final String url = _discordWebhookController.text.trim();
    if (url.isEmpty || !url.startsWith('http')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid Discord Webhook URL first.')),
      );
      return;
    }

    setState(() {
      _isDiscordTesting = true;
    });

    try {
      final String creator = _discordCreatorController.text.trim().isNotEmpty
          ? _discordCreatorController.text.trim()
          : 'Host';
      
      final Color color = Theme.of(context).colorScheme.primary;
      final int embedColor = color.toARGB32() & 0xFFFFFF;

      await const DiscordWebhookService().sendTestNotification(
        webhookUrl: url,
        creatorName: creator,
        themeColor: embedColor,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Test message sent successfully to Discord!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send test message: ${describeError(e)}')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isDiscordTesting = false;
        });
      }
    }
  }

  Future<void> _runAction(
    Future<ActionResult> Function(BifrostServer server) action, {
    required VoidCallback retry,
    bool requiresStopped = false,
  }) async {
    if (!mounted || _isBusy) return;
    final BifrostServer? server = widget.serverManager.serverByPath(widget.serverPath);
    if (server == null || (requiresStopped && !_canChangeWorld(server))) return;
    setState(() {
      _isBusy = true;
      _message = null;
    });
    ActionResult result;
    try {
      result = await action(server);
    } catch (error) {
      result = ActionFailure(describeError(error));
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _isBusy = false;
      _worldFailure = result.isFailure
          ? (message: result.message, retry: retry, requiresStopped: requiresStopped)
          : null;
    });
    if (result.isSuccess) {
      showActionResult(context, result);
      await _loadWorldPath();
    } else {
      _showWorldFailure();
    }
  }

  void _showWorldFailure() {
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  Future<void> _exportWorld() => _runAction(
        widget.serverManager.exportWorldBackup,
        retry: _exportWorld,
      );

  Future<void> _confirmRegenerate() async {
    final BifrostServer? server = widget.serverManager.serverByPath(widget.serverPath);
    if (server == null || _isBusy || !_canChangeWorld(server)) return;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          scrollable: true,
          icon: const Icon(Icons.casino_rounded),
          title: const Text('Generate a new world?'),
          content: Text(
            'The current world of ${server.name} will be replaced by a new one '
            'with a random seed the next time the server starts.\n\n'
            'A copy of the current world is kept in the server\'s backups folder.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Generate new world'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await _runAction(
      widget.serverManager.regenerateWorld,
      retry: _confirmRegenerate,
      requiresStopped: true,
    );
  }

  Future<void> _uploadWorld() async {
    final BifrostServer? server = widget.serverManager.serverByPath(widget.serverPath);
    if (server == null || _isBusy || !_canChangeWorld(server)) return;
    final String? selectedPath;
    try {
      selectedPath = await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Select world folder to upload',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _worldFailure = (
          message: describeError(error),
          retry: _uploadWorld,
          requiresStopped: true,
        );
      });
      _showWorldFailure();
      return;
    }
    if (selectedPath == null || selectedPath.trim().isEmpty) {
      return;
    }
    final String sourcePath = selectedPath;
    await _runAction(
      (BifrostServer current) => widget.serverManager.importWorldFromDirectory(
        server: current,
        sourcePath: sourcePath,
      ),
      retry: _uploadWorld,
      requiresStopped: true,
    );
  }

  Future<void> _openWorldFiles() async {
    final String? path = _worldPath;
    if (path == null || path.trim().isEmpty) {
      return;
    }
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        await _fileManagerService.openFolder(path);
        return;
      }
      setState(() {
        _message = 'Opening folders is configured for Android file managers.';
      });
    } on FileManagerServiceException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = describeError(error);
      });
    }
  }

  void _openGoogleDriveSync(BifrostServer server) {
    Navigator.of(context).push(
      MaterialPageRoute<GoogleDriveSyncPage>(
        builder: (BuildContext context) {
          return GoogleDriveSyncPage(
            serverPath: server.path,
            serverManager: widget.serverManager,
          );
        },
      ),
    );
  }

  void _openWorldOptions(BifrostServer server) {
    Navigator.of(context).push(
      MaterialPageRoute<WorldOptionsPage>(
        builder: (BuildContext context) {
          return WorldOptionsPage(
            serverPath: server.path,
            serverManager: widget.serverManager,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final BifrostServer? server = widget.serverManager.serverByPath(widget.serverPath);
    if (server == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('World')),
        body: ReadableWidth(child: const Center(child: Text('Server no longer exists.'))),
      );
    }

    final ThemeData theme = Theme.of(context);
    final bool canChangeWorld = _canChangeWorld(server);

    return Scaffold(
      endDrawer: ServerNavigationDrawer(
        server: server,
        selectedIndex: ServerDrawerIndex.world,
        serverManager: widget.serverManager,
      ),
      appBar: AppBar(
        leading: IconButton(
          onPressed: _goHome,
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back to server dashboard',
        ),
        title: Text('${server.name} World'),
        actions: <Widget>[
          Builder(
            builder: (BuildContext context) {
              return IconButton(
                onPressed: () => Scaffold.of(context).openEndDrawer(),
                icon: const Icon(Icons.menu_rounded),
                tooltip: 'Server menu',
              );
            },
          ),
        ],
      ),
      body: ReadableWidth(child: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.all(12),
        children: <Widget>[
          if (_worldFailure case final failure?) ...<Widget>[
            InlineErrorPanel(
              message: failure.message,
              onRetry: _isBusy || (failure.requiresStopped && !canChangeWorld)
                  ? null
                  : failure.retry,
            ),
            const SizedBox(height: 10),
          ],
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _message != null
                ? Padding(
                    key: ValueKey<String>(_message!),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _WorldMessage(message: _message!),
                  )
                : const SizedBox.shrink(key: ValueKey<String>('no-msg')),
          ),
          _WorldHeaderCard(
            worldPath: _worldPath ?? 'Resolving world folder...',
            canChangeFiles: canChangeWorld,
          ),
          const SizedBox(height: 12),
          ResponsiveTileGroup(
            children: <Widget>[
              _WorldActionTile(
                title: 'Download',
                subtitle: 'Copy world to backups',
                icon: Icons.download_rounded,
                enabled: !_isBusy && canChangeWorld,
                onTap: _exportWorld,
              ),
              if (GoogleDriveSyncService.isAvailable)
                _WorldActionTile(
                  title: 'Google Drive',
                  subtitle: 'Backup world to Drive',
                  icon: Icons.cloud_upload_rounded,
                  enabled: !_isBusy,
                  onTap: () => _openGoogleDriveSync(server),
                ),

              _WorldActionTile(
                title: 'Upload',
                subtitle: 'Replace world from folder',
                icon: Icons.upload_rounded,
                enabled: !_isBusy && canChangeWorld,
                onTap: _uploadWorld,
              ),
              _WorldActionTile(
                title: 'Options',
                subtitle: 'Seed, datapacks, gamerules',
                icon: Icons.tune_rounded,
                enabled: !_isBusy,
                onTap: () => _openWorldOptions(server),
              ),
              _WorldActionTile(
                title: 'Files',
                subtitle: 'Open world in file manager',
                icon: Icons.folder_open_rounded,
                enabled: !_isBusy,
                onTap: _openWorldFiles,
              ),
              _WorldActionTile(
                title: 'Generate',
                subtitle: 'Regenerate random seed',
                icon: Icons.casino_rounded,
                enabled: !_isBusy && canChangeWorld,
                onTap: _confirmRegenerate,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.notifications_active_rounded,
                          color: theme.colorScheme.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Discord Integration',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enable Discord Webhook'),
                    subtitle: const Text('Send status notifications to a Discord channel.'),
                    value: _discordEnabled,
                    onChanged: (bool value) {
                      setState(() {
                        _discordEnabled = value;
                      });
                      _saveDiscordSettings();
                    },
                  ),
                  if (_discordEnabled) ...[
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: TextField(
                        controller: _discordWebhookController,
                        keyboardType: TextInputType.url,
                        decoration: InputDecoration(
                          labelText: 'Webhook URL',
                          helperText: 'Paste the Discord channel Webhook URL here.',
                          suffixIcon: IconButton(
                            onPressed: () {
                              _saveDiscordSettings();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Saved Discord Webhook URL.')),
                              );
                            },
                            icon: const Icon(Icons.save_rounded),
                            tooltip: 'Save Webhook URL',
                          ),
                        ),
                        onSubmitted: (_) {
                          _saveDiscordSettings();
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: TextField(
                        controller: _discordCreatorController,
                        keyboardType: TextInputType.name,
                        decoration: InputDecoration(
                          labelText: 'Server Host / Creator Name',
                          helperText: 'Attributed as creator in Discord notifications.',
                          suffixIcon: IconButton(
                            onPressed: () {
                              _saveDiscordSettings();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Saved Creator Name.')),
                              );
                            },
                            icon: const Icon(Icons.save_rounded),
                            tooltip: 'Save Creator Name',
                          ),
                        ),
                        onSubmitted: (_) {
                          _saveDiscordSettings();
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Notification Triggers',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Notify on Server Start'),
                      subtitle: const Text('Sends a message when the server goes Live.'),
                      value: _discordNotifyOnStart,
                      onChanged: (bool value) {
                        setState(() {
                          _discordNotifyOnStart = value;
                        });
                        _saveDiscordSettings();
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Notify on Server Stop'),
                      subtitle: const Text('Sends a message when the server is stopped.'),
                      value: _discordNotifyOnStop,
                      onChanged: (bool value) {
                        setState(() {
                          _discordNotifyOnStop = value;
                        });
                        _saveDiscordSettings();
                      },
                    ),
                    if (GoogleDriveSyncService.isAvailable)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Notify on World Sync'),
                        subtitle: const Text('Sends a message when Google Drive syncs backups.'),
                        value: _discordNotifyOnSync,
                        onChanged: (bool value) {
                          setState(() {
                            _discordNotifyOnSync = value;
                          });
                          _saveDiscordSettings();
                        },
                      ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _isDiscordTesting
                            ? null
                            : () => _sendTestDiscordMessage(server),
                        icon: _isDiscordTesting
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: theme.colorScheme.onPrimary,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                        label: const Text('Send Test Message'),
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.colorScheme.primary,
                          foregroundColor: theme.colorScheme.onPrimary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _isBusy
                ? const Padding(
                    key: ValueKey<String>('busy'),
                    padding: EdgeInsets.only(top: 16),
                    child: LinearProgressIndicator(),
                  )
                : const SizedBox.shrink(key: ValueKey<String>('idle')),
          ),
        ],
      )),
    );
  }
}
