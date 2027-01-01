part of '../server_page.dart';

class _CloudSyncPanel extends StatefulWidget {
  const _CloudSyncPanel({
    required this.server,
    required this.isReceived,
    required this.ownerEmail,
    required this.lastSyncTime,
    required this.isSyncing,
    required this.activeSyncMode,
    required this.activeSyncProgresses,
    required this.onPullPressed,
    required this.onPushPressed,
  });

  final BifrostServer server;
  final bool isReceived;
  final String? ownerEmail;
  final DateTime? lastSyncTime;
  final bool isSyncing;
  final String? activeSyncMode;
  final List<double> activeSyncProgresses;
  final VoidCallback onPullPressed;
  final VoidCallback onPushPressed;

  @override
  State<_CloudSyncPanel> createState() => _CloudSyncPanelState();
}

class _CloudSyncPanelState extends State<_CloudSyncPanel> {
  int? _pressedButtonIndex;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    final String formattedSyncTime = widget.lastSyncTime != null
        ? _formatDateTime(widget.lastSyncTime!)
        : 'Never';

    final IconData statusIcon = widget.isSyncing
        ? Icons.cloud_sync_rounded
        : (widget.isReceived ? Icons.cloud_download_rounded : Icons.cloud_done_rounded);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              statusIcon,
              color: colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Shared World',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Last Synced: $formattedSyncTime',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 180,
            child: ExpressiveButtonRow(
              spacing: 3.0,
              weights: <double>[
                1.5 + (1.5 * widget.activeSyncProgresses[0]),
                1.5 + (1.5 * widget.activeSyncProgresses[1]),
              ],
              children: <Widget>[
                MaterialExpressiveButton(
                  onPressed: widget.isSyncing ? null : widget.onPullPressed,
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Pull'),
                  backgroundColor: colors.secondaryContainer,
                  foregroundColor: colors.onSecondaryContainer,
                  pressedBackgroundColor: colors.secondary,
                  pressedForegroundColor: colors.onSecondary,
                  expanded: true,
                  isActive: widget.activeSyncMode == 'pull',
                  siblingDirection: _pressedButtonIndex == null || _pressedButtonIndex == 0
                      ? 0.0
                      : (0 < _pressedButtonIndex! ? -1.0 : 1.0),
                  hideLabelWhenInactive: widget.isSyncing,
                  onPressStateChanged: (bool isPressed) {
                    setState(() {
                      _pressedButtonIndex = isPressed ? 0 : null;
                    });
                  },
                  borderRadiusBuilder: (double radius) {
                    return BorderRadius.only(
                      topLeft: Radius.circular(radius),
                      bottomLeft: Radius.circular(radius),
                      topRight: Radius.circular(radius * 0.3),
                      bottomRight: Radius.circular(radius * 0.3),
                    );
                  },
                ),
                MaterialExpressiveButton(
                  onPressed: widget.isSyncing ? null : widget.onPushPressed,
                  icon: const Icon(Icons.upload_rounded),
                  label: const Text('Push'),
                  backgroundColor: colors.tertiaryContainer,
                  foregroundColor: colors.onTertiaryContainer,
                  pressedBackgroundColor: colors.tertiary,
                  pressedForegroundColor: colors.onTertiary,
                  expanded: true,
                  isActive: widget.activeSyncMode == 'push',
                  siblingDirection: _pressedButtonIndex == null || _pressedButtonIndex == 1
                      ? 0.0
                      : (1 < _pressedButtonIndex! ? -1.0 : 1.0),
                  hideLabelWhenInactive: widget.isSyncing,
                  onPressStateChanged: (bool isPressed) {
                    setState(() {
                      _pressedButtonIndex = isPressed ? 1 : null;
                    });
                  },
                  borderRadiusBuilder: (double radius) {
                    return BorderRadius.only(
                      topLeft: Radius.circular(radius * 0.3),
                      bottomLeft: Radius.circular(radius * 0.3),
                      topRight: Radius.circular(radius),
                      bottomRight: Radius.circular(radius),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    final DateTime local = dateTime.toLocal();
    return '${local.month}/${local.day}/${local.year} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}
