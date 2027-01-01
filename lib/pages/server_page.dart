import 'package:bifrost/components/expressive_motion.dart';
import 'package:bifrost/components/readable_width.dart';
import 'package:bifrost/components/action_result_snack_bar.dart';
import 'package:bifrost/components/inline_error_panel.dart';
import 'package:bifrost/models/action_result.dart';
import 'dart:io';
import 'dart:math' as math;
import 'dart:convert';

import 'package:bifrost/components/server_lifecycle_controls.dart';
import 'package:bifrost/components/server_status_badge.dart';
import 'package:bifrost/models/server_phase.dart';
import 'package:bifrost/components/server_navigation_drawer.dart';
import 'package:bifrost/components/material_expressive_button.dart';
import 'package:bifrost/models/bifrost_server.dart';
import 'package:bifrost/models/server_activity.dart';
import 'package:bifrost/services/server/server_preferences.dart';
import 'package:bifrost/services/server_manager_service.dart';
import 'package:bifrost/services/google_drive_sync_service.dart';
import 'package:bifrost/utils/error_text.dart';
import 'package:bifrost/utils/settings_repository.dart';
import 'package:bifrost/components/material_compat.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:googleapis/drive/v3.dart' as drive;

part 'server_page/info_panels.dart';
part 'server_page/online_avatars.dart';
part 'server_page/cloud_sync_panel.dart';
part 'server_page/activity_panel.dart';

class ServerPage extends StatefulWidget {
  const ServerPage({
    super.key,
    required this.serverPath,
    required this.serverManager,
  });

  final String serverPath;
  final ServerManagerService serverManager;

  @override
  State<ServerPage> createState() => _ServerPageState();
}

class _ServerPageState extends State<ServerPage>
    with SingleTickerProviderStateMixin {
  String? _localIpAddress;
  bool _isLoadingLocalIp = true;
  late final AnimationController _entranceController;

  bool _isShared = false;
  bool _isReceived = false;
  String? _fileId;
  String? _ownerEmail;
  String? _cloudVersion;
  String? _cloudType;
  bool _isLocalSyncing = false;
  late final List<double> _activeSyncProgresses;
  String? _activeSyncMode;
  ({String message, bool isPull})? _cloudSyncFailure;

  void _goHome() {
    Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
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

  Future<void> _checkSharedWorldStatus() async {
    if (!GoogleDriveSyncService.isAvailable) return;
    const ServerPreferences preferences = ServerPreferences();
    final BifrostServer? server = widget.serverManager.serverByPath(widget.serverPath);
    if (server == null) return;

    // 1. Show the cached link straight away.
    final DriveLink cached = await preferences.loadDriveLink(server.path);
    String? fileId = cached.fileId;
    if (cached.hasLink && mounted) {
      setState(() {
        _isShared = true;
        _isReceived = cached.isReceived;
        _fileId = fileId;
        _ownerEmail = cached.ownerEmail;
        _cloudVersion = cached.cloudVersion;
        _cloudType = cached.cloudType;
      });
    }

    // 2. Re-check with Drive at most every 5 minutes.
    final DateTime? lastVerified = cached.lastVerified;
    if (lastVerified != null &&
        DateTime.now().difference(lastVerified) < const Duration(minutes: 5)) {
      return;
    }

    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    var googleSignInUser = GoogleDriveSyncService.instance.currentUser;
    if (googleSignInUser == null) {
      try {
        googleSignInUser = await GoogleDriveSyncService.instance.signInSilently();
      } catch (e) {
        // Silent sign-in may fail if not previously authenticated or network unavailable.
        debugPrint('Silent Google Sign-In failed: $e');
      }
    }
    if (!mounted || googleSignInUser == null) return;

    try {
      final String expectedName = GoogleDriveSyncService.syncZipNameFor(server.name);
      drive.File? matchedFile;

      if (fileId != null) {
        // Returns null only when Drive says the file is gone; network and
        // other errors throw, so a bad connection never erases the link.
        matchedFile = await GoogleDriveSyncService.instance.getSyncFileById(fileId);
        if (!mounted) return;

        if (matchedFile == null) {
          await preferences.clearDriveLink(server.path);
          fileId = null;
          if (!mounted) return;
          setState(() {
            _isShared = false;
            _isReceived = false;
            _fileId = null;
            _ownerEmail = null;
            _cloudVersion = null;
            _cloudType = null;
          });
        }
      }

      // No (valid) cached ID: look the file up by its name.
      if (fileId == null) {
        matchedFile = await GoogleDriveSyncService.instance.getSyncFileByName(expectedName);
        if (!mounted) return;
      }

      if (matchedFile != null) {
        final bool isOwnedByMe = matchedFile.owners?.any(
              (owner) => owner.emailAddress?.toLowerCase() == googleSignInUser!.email.toLowerCase(),
            ) ??
            false;
        final String owner = matchedFile.owners?.first.emailAddress ?? 'Unknown';
        final Map<String, String>? metadata = _parseBifrostMetadata(matchedFile.description);
        final String? fileVersion = metadata?['version'];
        final String? fileType = metadata?['type'];

        await preferences.saveDriveLink(
          server.path,
          fileId: matchedFile.id!,
          isReceived: !isOwnedByMe,
          ownerEmail: owner,
          cloudVersion: fileVersion,
          cloudType: fileType,
        );
        if (!mounted) return;
        setState(() {
          _isShared = true;
          _isReceived = !isOwnedByMe;
          _fileId = matchedFile?.id;
          _ownerEmail = owner;
          _cloudVersion = fileVersion;
          _cloudType = fileType;
        });
      } else {
        // Nothing on Drive yet. Don't clear other settings: the world may
        // simply not have been backed up.
        setState(() {
          _isShared = false;
          _isReceived = false;
          _fileId = null;
          _ownerEmail = null;
          _cloudVersion = null;
          _cloudType = null;
        });
      }

      // Only record a check that actually reached Drive.
      await preferences.markDriveLinkVerified(server.path, DateTime.now());
    } catch (e) {
      debugPrint('Error verifying sync status: $e');
      // Not marked verified, so the next visit tries again.
    }
  }

  Future<void> _syncPull(BifrostServer server) async {
    if (_isLocalSyncing || widget.serverManager.isSyncing) return;

    final String? fileId = _fileId;
    if (fileId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot sync pull: Google Drive file ID is missing.')),
      );
      return;
    }

    final bool isMismatch = _cloudVersion != null && (_cloudVersion != server.version || _cloudType != server.type);
    final String warningText = isMismatch
        ? '\n\n⚠️ WARNING: Version Mismatch!\n'
          'The cloud world is for $_cloudType $_cloudVersion, but this server is configured for ${server.type} ${server.version}.\n'
          'Syncing may cause server launch failures or world corruption.'
        : '';

    final bool confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          scrollable: true,
          title: const Text('Sync world from cloud?'),
          content: Text(
            (_isReceived
                ? 'This will download and overwrite your current local world with the version shared by ${_ownerEmail ?? 'your friend'}.\n\n'
                  'A local backup of your current world will be saved automatically.'
                : 'This will download and overwrite your local world with your latest backup from Google Drive.\n\n'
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

    if (!confirm || !mounted) return;
    final BifrostServer? current = widget.serverManager.serverByPath(server.path);
    if (current == null) return;
    await _runLocalSync(
      () => widget.serverManager.downloadAndSyncWorldFromGoogleDrive(current, fileId),
      isPull: true,
    );
  }

  Future<void> _syncPush(BifrostServer server) => _runLocalSync(
        () => widget.serverManager.syncWorldToGoogleDrive(server),
        isPull: false,
      );

  Future<void> _runLocalSync(
    Future<ActionResult> Function() action, {
    required bool isPull,
  }) async {
    if (_isLocalSyncing || widget.serverManager.isSyncing) return;

    setState(() {
      _isLocalSyncing = true;
      _activeSyncMode = isPull ? 'pull' : 'push';
      _activeSyncProgresses[0] = isPull ? 1.0 : 0.0;
      _activeSyncProgresses[1] = isPull ? 0.0 : 1.0;
    });

    ActionResult result;
    try {
      result = await action();
    } catch (error) {
      result = ActionFailure(describeError(error));
    }
    if (!mounted) return;
    setState(() {
      _isLocalSyncing = false;
      _activeSyncMode = null;
      _activeSyncProgresses[0] = 0.0;
      _activeSyncProgresses[1] = 0.0;
      _cloudSyncFailure = result.isFailure
          ? (message: result.message, isPull: isPull)
          : null;
    });
    if (result.isSuccess) {
      showActionResult(context, result);
    }
  }

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _activeSyncProgresses = <double>[
      0.0,
      0.0,
    ];
    _loadLocalIpAddress();
    _checkSharedWorldStatus();
    // One immediate refresh; after that ServerManagerService's monitor keeps
    // status and console current while the server is active.
    final BifrostServer? server = widget.serverManager.serverByPath(widget.serverPath);
    if (server != null && (server.isOnline || server.isBusy)) {
      widget.serverManager.refreshServerStatusFor(widget.serverPath);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (AppSettings.disableAnimations) {
        _entranceController.value = 1.0;
      } else {
        _entranceController.forward();
      }
    });
  }

  @override
  void didUpdateWidget(ServerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
  }

  Future<void> _loadLocalIpAddress() async {
    try {
      final List<NetworkInterface> interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      final String? address = _bestLocalAddress(interfaces);
      if (!mounted) {
        return;
      }
      setState(() {
        _localIpAddress = address;
        _isLoadingLocalIp = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _localIpAddress = null;
        _isLoadingLocalIp = false;
      });
    }
  }

  String? _bestLocalAddress(List<NetworkInterface> interfaces) {
    final List<String> candidates = <String>[
      for (final NetworkInterface networkInterface in interfaces)
        for (final InternetAddress address in networkInterface.addresses)
          if (_isUsableLanAddress(address.address)) address.address,
    ];

    if (candidates.isEmpty) {
      return null;
    }

    return candidates.firstWhere(
      (String address) => address.startsWith('192.168.'),
      orElse: () => candidates.first,
    );
  }

  bool _isUsableLanAddress(String address) {
    return !address.startsWith('127.') &&
        !address.startsWith('169.254.') &&
        !address.startsWith('0.');
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  Widget _staggeredChild(int index, int total, Widget child) {
    final double start = math.min(index / math.max(total, 1), 0.7);
    final double end = math.min(start + 0.5, 1.0);
    return AnimatedBuilder(
      animation: _entranceController,
      builder: (BuildContext context, Widget? c) {
        final double positionT = Interval(
          start,
          end,
          curve: ExpressiveMotion.defaultSpatial,
        ).transform(_entranceController.value);
        final double opacityT = Interval(
          start,
          end,
          curve: ExpressiveMotion.defaultEffects,
        ).transform(_entranceController.value);
        return Opacity(
          opacity: opacityT,
          child: Transform.translate(
            offset: Offset(0, 24 * (1 - positionT)),
            child: c,
          ),
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final BifrostServer? initialServer = widget.serverManager.serverByPath(widget.serverPath);
    final String serverName = initialServer?.name ?? 'Server';

    return Scaffold(
      endDrawer: ListenableBuilder(
        listenable: widget.serverManager,
        builder: (BuildContext context, Widget? child) {
          final BifrostServer? server = widget.serverManager.serverByPath(widget.serverPath);
          if (server == null) {
            return const SizedBox.shrink();
          }
          return ServerNavigationDrawer(
            server: server,
            selectedIndex: ServerDrawerIndex.dashboard,
            serverManager: widget.serverManager,
          );
        },
      ),
      appBar: AppBar(
        leading: IconButton(
          onPressed: _goHome,
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back to servers',
        ),
        title: Text(serverName),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ListenableBuilder(
              listenable: widget.serverManager,
              builder: (BuildContext context, Widget? child) {
                final BifrostServer? server = widget.serverManager.serverByPath(widget.serverPath);
                return ServerStatusBadge(
                  phase: server?.phase ?? ServerPhase.offline,
                  hasReportedWorldLoading: widget.serverManager.hasReportedWorldLoadingFor(widget.serverPath),
                );
              },
            ),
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
      body: ReadableWidth(child: ListenableBuilder(
        listenable: widget.serverManager,
        builder: (BuildContext context, Widget? child) {
          final BifrostServer? server = widget.serverManager.serverByPath(widget.serverPath);

          if (server == null) {
            return const Center(child: Text('Server no longer exists.'));
          }

          final ThemeData theme = Theme.of(context);
          final ColorScheme colors = theme.colorScheme;
          final int totalSections = _isShared ? 6 : 5;
          final List<String> onlinePlayers = server.isOnline
              ? widget.serverManager.onlinePlayersFor(server.path)
              : const <String>[];

          return ListView(
            padding: const EdgeInsets.all(12),
            children: <Widget>[
              _staggeredChild(
                0,
                totalSections,
                _HeroPanel(server: server, onlinePlayers: onlinePlayers),
              ),
              const SizedBox(height: 12),
              _staggeredChild(
                1,
                totalSections,
                ServerLifecycleControls(
                  key: ValueKey<String>(server.path),
                  showRestart: true,
                  server: server,
                  serverManager: widget.serverManager,
                ),
              ),
              if (_isShared) ...[
                const SizedBox(height: 12),
                if (_cloudSyncFailure case final failure?) ...<Widget>[
                  InlineErrorPanel(
                    message: failure.message,
                    onRetry: _isLocalSyncing || widget.serverManager.isSyncing
                        ? null
                        : () => failure.isPull ? _syncPull(server) : _syncPush(server),
                  ),
                  const SizedBox(height: 8),
                ],
                _staggeredChild(
                  2,
                  totalSections,
                  _CloudSyncPanel(
                    server: server,
                    isReceived: _isReceived,
                    ownerEmail: _ownerEmail,
                    lastSyncTime: widget.serverManager.lastSyncTimeFor(server.path),
                    isSyncing: _isLocalSyncing || widget.serverManager.isSyncing,
                    activeSyncMode: _activeSyncMode,
                    activeSyncProgresses: _activeSyncProgresses,
                    onPullPressed: () => _syncPull(server),
                    onPushPressed: () => _syncPush(server),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _staggeredChild(
                _isShared ? 3 : 2,
                totalSections,
                _LocalNetworkPanel(
                  isLoading: _isLoadingLocalIp,
                  ipAddress: _localIpAddress,
                ),
              ),
              const SizedBox(height: 12),
              _staggeredChild(
                _isShared ? 4 : 3,
                totalSections,
                _ServerDetailsPanel(
                  server: server,
                  serverManager: widget.serverManager,
                  onlinePlayers: onlinePlayers,
                ),
              ),
              const SizedBox(height: 12),
              _staggeredChild(
                _isShared ? 5 : 4,
                totalSections,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Runtime Message',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Text(
                        server.runtimeMessage?.trim().isNotEmpty == true
                            ? server.runtimeMessage!
                            : 'No runtime message yet.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _ActivityPanel(
                entries: widget.serverManager.activityFor(server.path),
              ),
            ],
          );
        },
      )),
    );
  }
}
