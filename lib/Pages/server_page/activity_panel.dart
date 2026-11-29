part of '../server_page.dart';

/// Recent events for this server (see `ServerManagerService.activityFor`):
/// status changes, refused or failed actions, Drive syncs, Discord problems.
class _ActivityPanel extends StatelessWidget {
  const _ActivityPanel({required this.entries});

  final List<ServerActivity> entries;

  static const int _shown = 10;

  static String _time(DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Activity',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(18),
          ),
          child: entries.isEmpty
              ? Text(
                  'Events for this server will appear here: status changes, '
                  'syncs, and anything that fails in the background.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final ServerActivity entry in entries.take(_shown))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Icon(
                              entry.isError
                                  ? Icons.error_outline_rounded
                                  : Icons.circle,
                              size: entry.isError ? 16 : 8,
                              color: entry.isError ? colors.error : colors.primary,
                              semanticLabel: entry.isError ? 'Problem' : null,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _time(entry.at),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                entry.message,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: entry.isError ? colors.error : colors.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
