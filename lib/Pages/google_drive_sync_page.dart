import 'dart:async';
import 'dart:convert';

import 'package:bifrost/Components/readable_width.dart';
import 'package:bifrost/Components/action_result_snack_bar.dart';
import 'package:bifrost/Components/inline_error_panel.dart';
import 'package:bifrost/Models/action_result.dart';
import 'package:bifrost/Components/material_compat.dart';
import 'package:bifrost/Services/device_service.dart';
import 'package:bifrost/Models/bifrost_server.dart';
import 'package:bifrost/Services/Server/server_preferences.dart';
import 'package:bifrost/Utils/error_text.dart';
import 'package:bifrost/Services/server_manager_service.dart';
import 'package:bifrost/Services/google_drive_sync_service.dart';

import 'package:googleapis/drive/v3.dart' as drive;

part 'google_drive_sync_page/account_card.dart';
part 'google_drive_sync_page/sync_controls_card.dart';
part 'google_drive_sync_page/share_card.dart';
part 'google_drive_sync_page/friends_worlds_card.dart';

class GoogleDriveSyncPage extends StatefulWidget {
  const GoogleDriveSyncPage({
    super.key,
    this.serverPath,
    required this.serverManager,
    this.driveService,
  });

  final String? serverPath;
  final ServerManagerService serverManager;
  final GoogleDriveSyncService? driveService;

  @override
  State<GoogleDriveSyncPage> createState() => _GoogleDriveSyncPageState();
}

class _GoogleDriveSyncPageState extends State<GoogleDriveSyncPage> {
  late final GoogleDriveSyncService _driveService =
      widget.driveService ?? GoogleDriveSyncService.instance;
  late final StreamSubscription<GoogleDriveUser?> _userSubscription;
  final TextEditingController _emailController = TextEditingController();
  final GlobalKey _syncFailureKey = GlobalKey();
  bool _shareCanEdit = true;

  bool _isAutoSyncEnabled = false;
  bool _isLoadingDriveFiles = false;
  bool _isSharing = false;
  bool _isRevoking = false;
  bool _isPerformingAction = false;
  bool _isSigningIn = false;
  String? _signInError;
  String? _loadError;
  ({String message, VoidCallback retry, bool isImport})? _syncFailure;
  List<drive.File> _sharedWorlds = <drive.File>[];
  List<drive.Permission> _currentPermissions = <drive.Permission>[];
  String? _currentFileId;

  double _totalRamMb = 4096;
  bool _isCheckingAuth = true;

  @override
  void initState() {
    super.initState();
    widget.serverManager.addListener(_onServerManagerChange);
    _userSubscription = _driveService.onCurrentUserChanged.listen((user) {
      if (mounted) {
        setState(() {});
        if (user != null) {
          _loadDriveData();
        }
      }
    });
    _loadSettings();
    _loadDeviceRam();
    if (_driveService.currentUser != null) {
      setState(() {
        _isCheckingAuth = false;
      });
      _loadDriveData();
    } else {
      _driveService.signInSilently().then((user) {
        if (mounted) {
          setState(() {
            _isCheckingAuth = false;
          });
          if (user != null) {
            _loadDriveData();
          }
        }
      });
    }
  }

  Future<void> _loadDeviceRam() async {
    final double total = await DeviceService.getTotalRamMb();
    if (mounted) {
      setState(() {
        _totalRamMb = total;
      });
    }
  }

  @override
  void dispose() {
    widget.serverManager.removeListener(_onServerManagerChange);
    _userSubscription.cancel();
    _emailController.dispose();
    super.dispose();
  }

  void _onServerManagerChange() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadSettings() async {
    final String? serverPath = widget.serverPath;
    if (serverPath == null) return;
    final bool enabled = await const ServerPreferences().isAutoSyncEnabled(serverPath);
    if (!mounted) return;
    setState(() {
      _isAutoSyncEnabled = enabled;
    });
  }

  Future<void> _toggleAutoSync(bool value) async {
    final String? serverPath = widget.serverPath;
    if (serverPath == null) return;
    await const ServerPreferences().setAutoSyncEnabled(serverPath, value);
    if (!mounted) return;
    setState(() {
      _isAutoSyncEnabled = value;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          value
              ? 'Auto-Sync enabled. World will sync after 5 minutes of playtime.'
              : 'Auto-Sync disabled.',
        ),
      ),
    );
  }

  Future<void> _loadDriveData() async {
    if (!mounted || _isLoadingDriveFiles) return;
    setState(() => _isLoadingDriveFiles = true);

    try {
      final files = await _driveService.listAvailableWorldSyncFiles();
      final BifrostServer? server = widget.serverPath != null
          ? widget.serverManager.serverByPath(widget.serverPath!)
          : null;
      
      String? matchedFileId;
      if (server != null) {
        final expectedName = GoogleDriveSyncService.syncZipNameFor(server.name);
        final currentUserEmail = _driveService.currentUser?.email;
        for (final file in files) {
          if (file.name == expectedName) {
            // Ensure the file is owned by the current user to avoid matching friends' shared files with the same name
            final isOwnedByMe = file.owners?.any(
              (owner) => owner.emailAddress?.toLowerCase() == currentUserEmail?.toLowerCase(),
            ) ?? false;
            
            if (isOwnedByMe || currentUserEmail == null) {
              matchedFileId = file.id;
              break;
            }
          }
        }
      }

      List<drive.Permission> perms = <drive.Permission>[];
      if (matchedFileId != null) {
        perms = await _driveService.getFilePermissions(matchedFileId);
      }

      if (mounted) {
        setState(() {
          _sharedWorlds = files;
          _currentFileId = matchedFileId;
          _currentPermissions = perms.where((p) => p.role != 'owner').toList();
          _isLoadingDriveFiles = false;
          _loadError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingDriveFiles = false;
          _loadError = 'Couldn’t load Google Drive data. ${describeError(e)}';
        });
      }
    }
  }

  Future<void> _signIn() async {
    if (_isSigningIn) return;
    setState(() => _isSigningIn = true);
    try {
      final GoogleDriveUser? user = await _driveService.signIn();
      if (!mounted || user == null) return;
      setState(() => _signInError = null);
      await _loadDriveData();
    } catch (e) {
      if (!mounted) return;
      setState(() => _signInError = 'Couldn’t sign in. ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _isSigningIn = false);
    }
  }

  Future<void> _signOut() async {
    await _driveService.signOut();
    if (!mounted) return;
    setState(() {
      _sharedWorlds = <drive.File>[];
      _currentPermissions = <drive.Permission>[];
      _currentFileId = null;
      _loadError = null;
      _syncFailure = null;
    });
  }

  Future<void> _manualSync(BifrostServer server) => _runSync(
        () => widget.serverManager.syncWorldToGoogleDrive(server),
        retry: () => _manualSync(server),
      );

  Future<void> _runSync(
    Future<ActionResult> Function() action, {
    required VoidCallback retry,
    bool isImport = false,
  }) async {
    if (!mounted || _isPerformingAction || widget.serverManager.isSyncing) return;
    setState(() => _isPerformingAction = true);
    ActionResult result;
    try {
      result = await action();
    } catch (error) {
      result = ActionFailure(describeError(error));
    }
    if (!mounted) return;
    setState(() {
      _isPerformingAction = false;
      _syncFailure = result.isFailure
          ? (message: result.message, retry: retry, isImport: isImport)
          : null;
    });
    if (result.isSuccess) {
      showActionResult(context, result);
      await _loadDriveData();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final BuildContext? errorContext = _syncFailureKey.currentContext;
        if (errorContext != null) Scrollable.ensureVisible(errorContext);
      });
    }
  }

  Future<void> _shareWorld() async {
    final email = _emailController.text.trim();
    final fileId = _currentFileId;
    if (email.isEmpty || fileId == null) return;

    setState(() {
      _isSharing = true;
    });

    try {
      await _driveService.shareWorldFile(
        fileId: fileId,
        friendEmail: email,
        canEdit: _shareCanEdit,
      );
      if (!mounted) return;
      _emailController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Successfully shared world with $email')),
      );
      await _loadDriveData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to share: ${describeError(e)}')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSharing = false;
        });
      }
    }
  }

  Future<void> _revokePermission(String permissionId, String email) async {
    final fileId = _currentFileId;
    if (fileId == null) return;

    setState(() {
      _isRevoking = true;
    });

    try {
      await _driveService.revokeSharingPermission(fileId: fileId, permissionId: permissionId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Access revoked for $email')),
      );
      await _loadDriveData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to revoke permission: ${describeError(e)}')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isRevoking = false;
        });
      }
    }
  }

  Future<void> _importFriendWorld(BifrostServer server, drive.File file) async {
    final String ownerEmail = file.owners?.firstOrNull?.emailAddress ?? 'Unknown';
    final metadata = _parseBifrostMetadata(file.description);
    final String? fileVersion = metadata?['version'];
    final String? fileType = metadata?['type'];

    final bool isMismatch = fileVersion != null && (fileVersion != server.version || fileType != server.type);
    final String warningText = isMismatch
        ? '\n\n⚠️ WARNING: Version Mismatch!\n'
          'The shared world is for $fileType $fileVersion, but your local server is configured for ${server.type} ${server.version}.\n'
          'Syncing may cause server launch failures or world corruption.'
        : '';

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          scrollable: true,
          title: const Text('Sync world from friend?'),
          content: Text(
            ('This will download and overwrite your current local world with the version shared by $ownerEmail.\n\n'
            'A local backup of your current world will be saved automatically.') + warningText,
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Download & Sync'),
            ),
          ],
        );
      },
    ) ?? false;

    if (confirm != true || !mounted) return;
    final BifrostServer? current = widget.serverManager.serverByPath(server.path);
    if (current == null) return;
    await _runSync(
      () => widget.serverManager.downloadAndSyncWorldFromGoogleDrive(current, file.id!),
      retry: () => _importFriendWorld(current, file),
      isImport: true,
    );
  }

  String _formatPlaytime(int seconds) {
    final int minutes = seconds ~/ 60;
    final int remainingSecs = seconds % 60;
    return '${minutes}m ${remainingSecs}s';
  }

  String _formatDateTime(DateTime? dateTime) {
    if (dateTime == null) return 'Never';
    final local = dateTime.toLocal();
    return '${local.month}/${local.day}/${local.year} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  String _cleanFileName(String name) {
    return GoogleDriveSyncService.serverNameFromSyncZip(name);
  }

  Map<String, String>? _parseBifrostMetadata(String? description) {
    if (description == null) return null;
    final marker = 'BifrostMetadata:';
    final index = description.indexOf(marker);
    if (index == -1) return null;
    try {
      final jsonStr = description.substring(index + marker.length).trim();
      final Map<String, dynamic> decoded = Map<String, dynamic>.from(jsonDecode(jsonStr));
      return decoded.map((key, value) => MapEntry(key, value.toString()));
    } catch (e) {
      debugPrint('Error parsing BifrostMetadata: $e');
      return null;
    }
  }

  double _parseMemoryLabelToMb(String label) {
    try {
      final clean = label.toUpperCase().replaceAll('GB', '').replaceAll('MB', '').trim();
      final value = double.parse(clean);
      if (label.toUpperCase().contains('GB')) {
        return value * 1024;
      }
      return value;
    } catch (_) {
      return 2048;
    }
  }

  String _formatRamLabel(double mb) {
    final double gb = mb / 1024;
    if (gb == gb.roundToDouble()) {
      return '${gb.toInt()} GB';
    }
    return '${gb.toStringAsFixed(1)} GB';
  }

  Future<void> _importAndCreateFriendWorld(drive.File file) async {
    final metadata = _parseBifrostMetadata(file.description);
    
    final String serverName = metadata?['serverName'] ?? _cleanFileName(file.name ?? 'shared_world');
    final String version = metadata?['version'] ?? '1.20.1';
    final String type = metadata?['type'] ?? 'Vanilla';
    final String originalMemoryLabel = metadata?['memoryLabel'] ?? '2.0 GB';

    double chosenRamMb = _parseMemoryLabelToMb(originalMemoryLabel);
    chosenRamMb = (chosenRamMb / 512).round() * 512.0;

    final double sliderMin = 512.0;
    final double sliderMax = ((_totalRamMb / 512).ceil() * 512.0).clamp(512.0, double.infinity);
    final int divisions = ((sliderMax - sliderMin) / 512).round().clamp(1, 256);

    chosenRamMb = chosenRamMb.clamp(sliderMin, sliderMax);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              scrollable: true,
              icon: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.cloud_download_rounded,
                  color: colors.onPrimaryContainer,
                ),
              ),
              title: const Text('Setup Server Automatically?'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('This will download the world and automatically configure a Minecraft server:'),
                  const SizedBox(height: 12),
                  Text('• Name: $serverName', style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('• Version: $version', style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('• Type: $type', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  
                  Text(
                    'Select Allocated RAM:',
                    style: TextStyle(fontWeight: FontWeight.bold, color: colors.primary),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    children: [
                      const Text(
                        'Memory:',
                        style: TextStyle(fontWeight: FontWeight.w500),
                      ),
                      Text(
                        _formatRamLabel(chosenRamMb),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: colors.primary,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    min: sliderMin,
                    max: sliderMax,
                    divisions: divisions,
                    value: chosenRamMb,
                    label: _formatRamLabel(chosenRamMb),
                    onChanged: (double value) {
                      setDialogState(() {
                        chosenRamMb = value;
                      });
                    },
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      Text(
                        _formatRamLabel(sliderMin),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                      ),
                      Text(
                        'Device Total: ${_formatRamLabel(_totalRamMb)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                      ),
                      Text(
                        _formatRamLabel(sliderMax),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'ArcadeLabs Bifrost will download the server binary (.jar) and setup the directories automatically.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Download & Setup'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirm != true || !mounted) return;

    final chosenMemoryLabel = _formatRamLabel(chosenRamMb);

    await _runSync(
      () => widget.serverManager.createAndSyncServerFromSharedFile(
        name: serverName,
        version: version,
        type: type,
        memoryLabel: chosenMemoryLabel,
        fileId: file.id!,
      ),
      retry: () => _importAndCreateFriendWorld(file),
      isImport: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final BifrostServer? server = widget.serverPath != null
        ? widget.serverManager.serverByPath(widget.serverPath!)
        : null;

    if (widget.serverPath != null && server == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Google Drive Sync')),
        body: ReadableWidth(child: const Center(child: Text('Server no longer exists.'))),
      );
    }

    final user = _driveService.currentUser;
    final isSyncingOrBusy = widget.serverManager.isSyncing || _isPerformingAction;
    final syncFailure = _syncFailure;

    return Scaffold(
      appBar: AppBar(
        title: widget.serverPath != null
            ? const Text('Google Drive Sync')
            : const Text('Shared Worlds'),
        actions: [
          if (user != null)
            IconButton(
              onPressed: _isLoadingDriveFiles ? null : _loadDriveData,
              icon: _isLoadingDriveFiles
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded),
              tooltip: 'Refresh Drive data',
            ),
        ],
      ),
      body: ReadableWidth(child: _isCheckingAuth
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
          if (user == null && _signInError != null) ...[
            InlineErrorPanel(
              message: _signInError!,
              onRetry: _isSigningIn ? null : _signIn,
            ),
            const SizedBox(height: 16),
          ],

          _AccountConnectionCard(
            user: user,
            onSignIn: _isSigningIn ? null : _signIn,
            onSignOut: _signOut,
          ),
          const SizedBox(height: 16),

          if (user != null) ...[
            if (_loadError case final String error) ...[
              InlineErrorPanel(
                message: error,
                onRetry: _isLoadingDriveFiles ? null : _loadDriveData,
              ),
              const SizedBox(height: 16),
            ],
            if (server != null) ...[
              _SyncControlsCard(
                server: server,
                isAutoSyncEnabled: _isAutoSyncEnabled,
                isSyncing: isSyncingOrBusy,
                playtimeText: _formatPlaytime(widget.serverManager.playtimeFor(server.path)),
                lastSyncText: _formatDateTime(widget.serverManager.lastSyncTimeFor(server.path)),
                onToggleAutoSync: _toggleAutoSync,
                onSyncNow: () => _manualSync(server),
                failure: syncFailure != null && !syncFailure.isImport
                    ? InlineErrorPanel(
                        key: _syncFailureKey,
                        message: syncFailure.message,
                        onRetry: isSyncingOrBusy ? null : () => _manualSync(server),
                      )
                    : null,
              ),
              const SizedBox(height: 16),
            ],

            if (server != null && _currentFileId != null) ...[
              _ShareSectionCard(
                emailController: _emailController,
                canEdit: _shareCanEdit,
                onCanEditChanged: (bool value) => setState(() => _shareCanEdit = value),
                isSharing: _isSharing,
                isRevoking: _isRevoking,
                permissions: _currentPermissions,
                onShare: _shareWorld,
                onRevoke: _revokePermission,
              ),
              const SizedBox(height: 16),
            ],

            if (syncFailure != null && syncFailure.isImport) ...[
              InlineErrorPanel(
                key: _syncFailureKey,
                message: syncFailure.message,
                onRetry: isSyncingOrBusy ? null : syncFailure.retry,
              ),
              const SizedBox(height: 16),
            ],
            _FriendsWorldsCard(
              sharedFiles: _sharedWorlds.where((file) {
                // Filter out current user's file to show friend worlds by checking ownership
                if (user.email.isNotEmpty && file.owners != null && file.owners!.isNotEmpty) {
                  final isOwnedByMe = file.owners!.any(
                    (owner) => owner.emailAddress?.toLowerCase() == user.email.toLowerCase(),
                  );
                  return !isOwnedByMe;
                }
                
                // Fallback to name check if owner details are not available
                if (server != null) {
                  final expectedName = GoogleDriveSyncService.syncZipNameFor(server.name);
                  return file.name != expectedName;
                }
                return true;
              }).toList(),
              isBusy: isSyncingOrBusy,
              onImport: (file) {
                if (server != null) {
                  _importFriendWorld(server, file);
                } else {
                  _importAndCreateFriendWorld(file);
                }
              },
              cleanName: _cleanFileName,
              formatDateTime: _formatDateTime,
              isGlobal: server == null,
              server: server,
            ),
          ],
        ],
      )),
    );
  }
}
