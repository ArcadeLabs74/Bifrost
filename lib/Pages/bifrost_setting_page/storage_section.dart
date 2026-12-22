part of '../bifrost_setting_page.dart';

class _StorageSection extends StatelessWidget {
  const _StorageSection({required this.state});

  final _SettingsPageState state;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    final TextStyle mainHeaderStyle =
        theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
          color: colors.onSurface,
        ) ??
        const TextStyle(fontWeight: FontWeight.bold, fontSize: 16);

    final TextStyle subheadingStyle =
        theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.bold,
          color: colors.onSurface,
        ) ??
        const TextStyle(fontWeight: FontWeight.bold, fontSize: 14);

    final TextStyle subtextStyle =
        theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant) ??
        TextStyle(fontSize: 12, color: colors.onSurfaceVariant);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.5)),
      ),
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: [
                Icon(
                  Icons.folder_shared_rounded,
                  color: colors.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text('Storage & Backups', style: mainHeaderStyle),
              ],
            ),
            const SizedBox(height: 16),
            Text('Server Storage', style: subheadingStyle),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Use default directory', style: subheadingStyle),
              value: state._useDefaultDirectory,
              onChanged: state._setDefaultDirectory,
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: ExpressiveMotion.defaultEffects,
              child: !state._useDefaultDirectory
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 8),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: SizedBox(
                              height: 40,
                              child: TextField(
                                controller: state._customPathController,
                                style: theme.textTheme.bodyMedium,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  labelText: 'Custom path',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (String value) {
                                  state._update(() {
                                    state._resolvedDirectoryPath =
                                        value.trim().isEmpty
                                        ? ServerDirectorySettings
                                              .defaultDirectoryPath
                                        : value.trim();
                                  });
                                  state._saveSettingsQuietly();
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            onPressed: state._pickDirectory,
                            icon: const Icon(
                              Icons.folder_open_rounded,
                              size: 20,
                            ),
                            style: IconButton.styleFrom(
                              minimumSize: const Size(40, 40),
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Path: ', style: subtextStyle),
                  Expanded(
                    child: SelectableText(
                      state._resolvedDirectoryPath,
                      style: subtextStyle.copyWith(fontFamily: 'monospace'),
                    ),
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: ExpressiveMotion.defaultEffects,
              child: state._statusMessage != null
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        state._statusMessage!,
                        style: subtextStyle.copyWith(color: colors.error),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            if (GoogleDriveSyncService.isAvailable) ...[
              const Divider(height: 24, thickness: 0.5),
              Text('Shared Worlds', style: subheadingStyle),
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('Manage Shared Worlds', style: subheadingStyle),
                subtitle: Text(
                  'Download co-op worlds shared by your friends',
                  style: subtextStyle,
                ),
                trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (BuildContext context) => GoogleDriveSyncPage(
                        serverPath: null,
                        serverManager: ServerManagerService(),
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
