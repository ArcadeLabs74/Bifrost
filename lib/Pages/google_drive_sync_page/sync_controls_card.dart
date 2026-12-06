part of '../google_drive_sync_page.dart';

class _SyncControlsCard extends StatelessWidget {
  const _SyncControlsCard({
    required this.server,
    required this.isAutoSyncEnabled,
    required this.isSyncing,
    required this.playtimeText,
    required this.lastSyncText,
    required this.onToggleAutoSync,
    required this.onSyncNow,
    this.failure,
  });

  final BifrostServer server;
  final bool isAutoSyncEnabled;
  final bool isSyncing;
  final String playtimeText;
  final String lastSyncText;
  final ValueChanged<bool> onToggleAutoSync;
  final VoidCallback onSyncNow;
  final InlineErrorPanel? failure;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: colors.outlineVariant),
      ),
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sync Status',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Auto-Sync World', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Sync world back to Drive after 5 minutes of play'),
              value: isAutoSyncEnabled,
              onChanged: onToggleAutoSync,
            ),
            const Divider(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                const Text('Active Playtime Tracker', style: TextStyle(fontWeight: FontWeight.w500)),
                Text(
                  playtimeText,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                const Text('Last Synced', style: TextStyle(fontWeight: FontWeight.w500)),
                Text(
                  lastSyncText,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (failure case final InlineErrorPanel panel) ...[
              panel,
              const SizedBox(height: 12),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: isSyncing ? null : onSyncNow,
                icon: isSyncing
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: colors.onPrimary),
                      )
                    : const Icon(Icons.cloud_upload_rounded),
                label: Text(isSyncing ? 'Syncing...' : 'Sync Now'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
