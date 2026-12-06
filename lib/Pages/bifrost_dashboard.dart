import 'package:bifrost/Components/readable_width.dart';
import 'package:bifrost/Models/server_phase.dart';
import 'package:bifrost/Components/action_result_snack_bar.dart';
import 'package:bifrost/Models/action_result.dart';
import 'dart:math' as math;

import 'package:bifrost/Components/add_server_window.dart';
import 'package:bifrost/Components/bifrost_container_transform.dart';
import 'package:bifrost/Components/eulawindow.dart';
import 'package:bifrost/Components/server_card.dart';
import 'package:bifrost/Models/bifrost_server.dart';
import 'package:bifrost/Pages/server_page.dart';
import 'package:bifrost/Components/onboarding_bottom_sheet.dart';
import 'package:bifrost/Pages/bifrost_setting_page.dart';
import 'package:bifrost/Services/device_service.dart';
import 'package:bifrost/Services/server_manager_service.dart';
import 'package:bifrost/Services/server_storage_service.dart';
import 'package:bifrost/Utils/error_text.dart';
import 'package:bifrost/Utils/settings_repository.dart';
import 'package:flutter/material.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  late final ServerManagerService _serverManager;
  late final AnimationController _staggerController;

  @override
  void initState() {
    super.initState();
    DeviceService.getTotalRamMb();
    _staggerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _serverManager = ServerManagerService();
    _serverManager.loadStoredServers().then((_) {
      if (mounted) {
        if (AppSettings.disableAnimations) {
          _staggerController.value = 1.0;
        } else {
          _staggerController.forward();
        }
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      OnboardingBottomSheet.showIfNeeded(context);
    });
  }

  Future<void> _grantStorageAccess() async {
    try {
      await const ServerStorageService().requestAllFilesAccess();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(describeError(error))),
      );
    }
  }

  void _openSettingsPage() {
    Navigator.of(context)
        .push(
          MaterialPageRoute<SettingsPage>(
            builder: (BuildContext context) => const SettingsPage(),
          ),
        )
        .then((_) {
          if (mounted) {
            _serverManager.loadStoredServers();
          }
        });
  }

  void _openServerPage(BifrostServer server) {
    Navigator.of(context).push(
      MaterialPageRoute<ServerPage>(
        builder: (BuildContext context) {
          return ServerPage(
            serverPath: server.path,
            serverManager: _serverManager,
          );
        },
      ),
    );
  }

  Future<void> _deleteServer(BifrostServer server) async {
    final bool? shouldDelete = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ColorScheme colors = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          icon: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colors.errorContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.delete_forever_rounded,
              color: colors.onErrorContainer,
            ),
          ),
          title: const Text('Delete Server'),
          content: Text(
            'Delete ${server.name}? This removes the server card and its local files.',
          ),
          actions: <Widget>[
            OutlinedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true || !mounted) {
      return;
    }

    final ActionResult result = await _serverManager.deleteServer(server);
    if (!mounted) {
      return;
    }
    showActionResult(context, result);
  }

  Future<void> _startServer(BifrostServer server) async {
    final bool eulaAccepted = await _serverManager.isEulaAccepted(server);
    if (!mounted) {
      return;
    }

    if (!eulaAccepted) {
      final bool accepted = await showEulaWindow(context) ?? false;
      if (!mounted || !accepted) {
        return;
      }

      final ActionResult eula = await _serverManager.acceptEula(server);
      if (!mounted) {
        return;
      }
      if (eula is ActionFailure) {
        showActionResult(context, eula);
        return;
      }
    }

    _serverManager.startServer(server);
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '$bytes B';
  }

  @override
  void dispose() {
    _staggerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final TextStyle titleStyle = theme.textTheme.displayMedium!.copyWith(
      fontFamily: 'OldNorth',
      fontWeight: FontWeight.w800,
      color: colors.onSurface,
      height: 1.1,
      letterSpacing: -0.5,
    );
    final double titleHeight =
        MediaQuery.textScalerOf(context).scale(titleStyle.fontSize!) * 1.1;

    return Scaffold(
      body: ReadableWidth(child: SafeArea(
        child: RefreshIndicator(
          onRefresh: _serverManager.loadStoredServers,
          child: CustomScrollView(
          // Lets pull-to-refresh work even when the list is short or empty.
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: <Widget>[
            // ── Hero AppBar ─────────────────────────────────
            SliverAppBar(
              pinned: true,
              floating: true,
              toolbarHeight: math.max(76.0, titleHeight + 24),
              title: FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Text('Bifröst', style: titleStyle),
              ),
              actions: <Widget>[
                IconButton(
                  onPressed: _openSettingsPage,
                  icon: const Icon(Icons.settings_rounded),
                  tooltip: 'Settings',
                ),
              ],
            ),
  
            // ── Content ─────────────────────────────────────
            ListenableBuilder(
              listenable: _serverManager,
              builder: (BuildContext context, Widget? child) {
                if (_serverManager.isLoadingServers) {
                  return const SliverFillRemaining(
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
  
                final String? loadError = _serverManager.loadErrorMessage;
                if (loadError != null && !_serverManager.isCreatingServer) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: _LoadErrorState(
                      message: loadError,
                      onRetry: _serverManager.loadStoredServers,
                      onGrantAccess: _grantStorageAccess,
                    ),
                  );
                }

                if (_serverManager.servers.isEmpty && !_serverManager.isCreatingServer) {
                  return SliverFillRemaining(
                    child: _EmptyState(colors: colors, theme: theme),
                  );
                }
  
                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  sliver: SliverList.builder(
                    itemCount: _serverManager.servers.length + (_serverManager.isCreatingServer ? 1 : 0),
                    itemBuilder: (BuildContext context, int index) {
                      if (_serverManager.isCreatingServer && index == 0) {
                        return Padding(
                          key: const ValueKey<String>('download'),
                          padding: const EdgeInsets.only(bottom: 12),
                          child: ServerDownloadCard(
                            serverName: _serverManager.activeDownloadServerName ?? 'Preparing server files...',
                            // The current step, or the jar name while downloading.
                            fileName: _serverManager.creationStage ==
                                        ServerCreationStage.downloading &&
                                    _serverManager.activeDownloadFileName != null
                                ? _serverManager.activeDownloadFileName
                                : _serverManager.creationStage.label,
                            progress: _serverManager.downloadProgress,
                            progressLabel: _serverManager.totalDownloadBytes == null
                                ? _formatBytes(_serverManager.downloadedBytes)
                                : '${_formatBytes(_serverManager.downloadedBytes)} / ${_formatBytes(_serverManager.totalDownloadBytes!)}',
                            onCancel: _serverManager.cancelCreateServer,
                          ),
                        );
                      }
  
                      final int serverIndex = _serverManager.isCreatingServer ? index - 1 : index;
                      final BifrostServer server = _serverManager.servers[serverIndex];
                      final int count = _serverManager.servers.length;
                      final double start = math.min(serverIndex / math.max(count, 1), 0.8);
                      final double end = math.min(start + 0.4, 1.0);
  
                      return AnimatedBuilder(
                        animation: _staggerController,
                        builder: (BuildContext context, Widget? child) {
                          final double t = Interval(
                            start,
                            end,
                            curve: Curves.easeOutCubic,
                          ).transform(_staggerController.value);
                          return Opacity(
                            opacity: t,
                            child: Transform.translate(
                              offset: Offset(0, 30 * (1 - t)),
                              child: child,
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: ServerCard(
                            name: server.name,
                            version: server.version,
                            serverType: server.type,
                            statusLabel: server.status,
                            memoryLabel: server.memoryLabel,
                            serverPath: server.path,
                            isOnline: server.isOnline,
                            isBusy: _serverManager.isCreatingServer || server.isBusy,
                            consoleLabel: server.consoleLabel,
                            runtimeMessage: server.runtimeMessage,
                            onStartServer: _serverManager.isCreatingServer
                                ? null
                                : () {
                                    _startServer(server);
                                  },
                            onStopServer: _serverManager.isCreatingServer
                                ? null
                                : () {
                                    _serverManager.stopServer(server);
                                  },
                            onDelete: _serverManager.isCreatingServer
                                ? null
                                : () {
                                    _deleteServer(server);
                                  },
                            onOpenDashboard: () {
                              _openServerPage(server);
                            },
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],
          ),
        ),
      )),
      floatingActionButton: ListenableBuilder(
        listenable: _serverManager,
        builder: (BuildContext context, Widget? child) {
          if (_serverManager.isLoadingServers || _serverManager.isCreatingServer) {
            return const SizedBox.shrink();
          }
          return BifrostContainerTransform<AddServerResult>(
            onClosed: (AddServerResult? newServer) async {
              if (newServer == null) {
                return;
              }
              if (!context.mounted) {
                return;
              }

              final ActionResult result = await _serverManager.createServer(newServer);
              if (!context.mounted) {
                return;
              }
              showActionResult(context, result);
            },
            closedBuilder: (BuildContext context, VoidCallback openContainer) {
              return FloatingActionButton.extended(
                heroTag: null,
                onPressed: openContainer,
                icon: const Icon(Icons.add_rounded),
                label: const Text('New Server'),
              );
            },
            openBuilder: (BuildContext context, VoidCallback closeContainer) {
              return const AddServerWindow();
            },
            openMockBuilder: (BuildContext context) {
              return const AddServerFlightShuttleMock();
            },
            openLayoutWrapper: (BuildContext context, Widget child) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  child: child,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.colors, required this.theme});

  final ColorScheme colors;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.dns_rounded,
                size: 40,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'No servers yet',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tap the button below to create your first Minecraft server.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when the server list can't be read, instead of "No servers yet",
/// which would wrongly suggest the servers are gone.
class _LoadErrorState extends StatelessWidget {
  const _LoadErrorState({
    required this.message,
    required this.onRetry,
    required this.onGrantAccess,
  });

  final String message;
  final Future<void> Function() onRetry;
  final Future<void> Function() onGrantAccess;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: colors.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.folder_off_rounded,
                size: 40,
                color: colors.onErrorContainer,
                semanticLabel: 'Error',
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Couldn\'t load your servers',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your server files have not been deleted.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: <Widget>[
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
                OutlinedButton.icon(
                  onPressed: onGrantAccess,
                  icon: const Icon(Icons.folder_open_rounded),
                  label: const Text('Grant storage access'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
