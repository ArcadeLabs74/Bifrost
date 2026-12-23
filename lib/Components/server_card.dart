import 'package:bifrost/Components/expressive_motion.dart';
import 'package:bifrost/Components/wavy_linear_progress_indicator.dart';
import 'package:bifrost/Services/file_manager_service.dart';
import 'package:bifrost/Utils/settings_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:bifrost/Components/material_compat.dart';

class ServerCard extends StatefulWidget {
  const ServerCard({
    super.key,
    required this.name,
    required this.version,
    required this.serverType,
    required this.statusLabel,
    required this.memoryLabel,
    this.serverPath,
    this.onDelete,
    this.lifecycleControls,
    this.onOpenDashboard,
    this.isBusy = false,
    this.isOnline = false,
    this.consoleLabel = 'Ready',
    this.runtimeMessage,
  });

  final String name;
  final String version;
  final String serverType;
  final String statusLabel;
  final String memoryLabel;
  final String? serverPath;
  final VoidCallback? onDelete;
  final Widget? lifecycleControls;
  final VoidCallback? onOpenDashboard;
  final bool isBusy;
  final bool isOnline;
  final String consoleLabel;
  final String? runtimeMessage;

  @override
  State<ServerCard> createState() => _ServerCardState();
}

class _ServerCardState extends State<ServerCard> {
  static const FileManagerService _fileManagerService = FileManagerService();
  double _scale = 1.0;

  Future<void> _openServerFolder(BuildContext context) async {
    final String? path = widget.serverPath;
    if (path == null || path.trim().isEmpty) {
      return;
    }

    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        await _fileManagerService.openFolder(path);
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Opening folders is currently configured for Android.'),
        ),
      );
    } on FileManagerServiceException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Unable to open the server folder in the file manager.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) >= 21;
    final Widget status = _StatusBadge(
      label: widget.statusLabel,
      isOnline: widget.isOnline,
    );

    return AnimatedScale(
      scale: _scale,
      duration: AppSettings.disableAnimations ? Duration.zero : const Duration(milliseconds: 350),
      curve: ExpressiveMotion.fastSpatial,
      child: Card.filled(
        color: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(
            color: widget.isOnline ? colors.primary : colors.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onOpenDashboard,
          onTapDown: (_) => setState(() => _scale = 0.97),
          onTapUp: (_) => setState(() => _scale = 1.0),
          onTapCancel: () => setState(() => _scale = 1.0),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: widget.isOnline
                            ? colors.primaryContainer
                            : colors.surfaceContainerHighest,
                        borderRadius: const BorderRadiusDirectional.only(
                          topStart: Radius.circular(16),
                          topEnd: Radius.circular(10),
                          bottomStart: Radius.circular(10),
                          bottomEnd: Radius.circular(16),
                        ),
                      ),
                      child: Icon(
                        Icons.storage_rounded,
                        size: 22,
                        color: widget.isOnline
                            ? colors.onPrimaryContainer
                            : colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            widget.name,
                            style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${widget.serverType} • ${widget.version}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!largeText) status,
                  ],
                ),
                if (largeText) ...<Widget>[
                  const SizedBox(height: 8),
                  status,
                ],
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _ServerMetric(
                        icon: Icons.memory_rounded,
                        label: 'RAM',
                        value: widget.memoryLabel,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ServerMetric(
                        icon: Icons.terminal_rounded,
                        label: 'Console',
                        value: widget.consoleLabel,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: widget.lifecycleControls ?? const SizedBox.shrink(),
                    ),
                    IconButton(
                      onPressed: widget.serverPath == null
                          ? null
                          : () => _openServerFolder(context),
                      tooltip: 'Open Folder',
                      icon: const Icon(Icons.folder_open_rounded),
                      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                    ),
                    IconButton(
                      onPressed: widget.isBusy || widget.isOnline
                          ? null
                          : widget.onDelete,
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline_rounded),
                      style: IconButton.styleFrom(
                        foregroundColor: colors.error,
                        minimumSize: const Size(48, 48),
                      ),
                    ),
                  ],
                ),
                if (widget.runtimeMessage != null &&
                    widget.runtimeMessage!.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      widget.runtimeMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatefulWidget {
  const _StatusBadge({
    required this.label,
    required this.isOnline,
  });

  final String label;
  final bool isOnline;

  @override
  State<_StatusBadge> createState() => _StatusBadgeState();
}

class _StatusBadgeState extends State<_StatusBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.6).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: ExpressiveMotion.slowEffects,
      ),
    );
    if (widget.isOnline && !AppSettings.disableAnimations) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(_StatusBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOnline && !AppSettings.disableAnimations && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if ((!widget.isOnline || AppSettings.disableAnimations) && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.reset();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Semantics(
      label: 'Status: ${widget.label}',
      excludeSemantics: true,
      child: AnimatedContainer(
      duration: AppSettings.disableAnimations ? Duration.zero : const Duration(milliseconds: 300),
      curve: ExpressiveMotion.defaultEffects,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: widget.isOnline
            ? colors.primaryContainer
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ScaleTransition(
            scale: widget.isOnline
                ? _pulseAnimation
                : const AlwaysStoppedAnimation<double>(1.0),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: widget.isOnline ? colors.primary : colors.outline,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              widget.label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: widget.isOnline
                    ? colors.onPrimaryContainer
                    : colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }
}

class ServerDownloadCard extends StatelessWidget {
  const ServerDownloadCard({
    super.key,
    required this.serverName,
    required this.progressLabel,
    this.fileName,
    this.progress,
    this.onCancel,
  });

  final String serverName;
  final String progressLabel;
  final String? fileName;
  final double? progress;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Card(
      elevation: 3.0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.cloud_download_rounded, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Downloading Server',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (onCancel != null) ...<Widget>[
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: onCancel,
                    tooltip: 'Cancel Download',
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(36, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Text(serverName, style: theme.textTheme.bodyMedium),
            if (fileName != null) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                fileName!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            WavyLinearProgressIndicator(
              value: progress,
              minHeight: 6,
            ),
            const SizedBox(height: 10),
            Text(
              progressLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerMetric extends StatelessWidget {
  const _ServerMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


