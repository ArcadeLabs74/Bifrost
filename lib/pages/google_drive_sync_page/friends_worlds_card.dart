part of '../google_drive_sync_page.dart';

class _FriendsWorldsCard extends StatelessWidget {
  const _FriendsWorldsCard({
    required this.sharedFiles,
    required this.isBusy,
    required this.onImport,
    required this.cleanName,
    required this.formatDateTime,
    required this.isGlobal,
    this.server,
  });

  final List<drive.File> sharedFiles;
  final bool isBusy;
  final Function(drive.File file) onImport;
  final String Function(String name) cleanName;
  final String Function(DateTime? date) formatDateTime;
  final bool isGlobal;
  final BifrostServer? server;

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
              'Shared Worlds from Friends',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            if (sharedFiles.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.folder_shared_outlined, size: 48, color: colors.outline),
                      const SizedBox(height: 12),
                      Text(
                        'No shared worlds found.',
                        style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Ask your friend to share their world zip file with your Gmail.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: sharedFiles.length,
                separatorBuilder: (context, index) => const Divider(height: 16),
                itemBuilder: (context, index) {
                  final file = sharedFiles[index];
                  final name = cleanName(file.name ?? 'shared_world');
                  final ownerName = file.owners?.first.displayName ?? 'Unknown';
                  final ownerEmail = file.owners?.first.emailAddress ?? 'unknown@gmail.com';
                  final lastModified = formatDateTime(file.modifiedTime);
                  final double sizeMb = (int.tryParse(file.size ?? '0') ?? 0) / (1024 * 1024);

                  final metadata = _parseBifrostMetadata(file.description);
                  final fileVersion = metadata?['version'];
                  final fileType = metadata?['type'];

                  final bool isMismatch = !isGlobal && server != null && fileVersion != null && 
                      (fileVersion != server!.version || fileType != server!.type);

                  return Row(
                    children: [
                      Icon(Icons.public_rounded, size: 36, color: colors.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Shared by: $ownerName ($ownerEmail)',
                              style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Updated: $lastModified (${sizeMb.toStringAsFixed(2)} MB)',
                              style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                            ),
                            if (isMismatch) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(Icons.warning_amber_rounded, size: 14, color: colors.error),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      'Version mismatch: $fileType $fileVersion',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: colors.error,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        onPressed: isBusy ? null : () => onImport(file),
                        icon: const Icon(Icons.download_rounded),
                        tooltip: isGlobal ? 'Download & Setup Server' : 'Sync & Replace World',
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
