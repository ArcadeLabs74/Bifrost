part of '../bifrost_setting_page.dart';

class _SupportSection extends StatelessWidget {
  const _SupportSection({required this.state});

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
                Icon(Icons.favorite_rounded, color: colors.primary, size: 20),
                const SizedBox(width: 8),
                Text('Support Project', style: mainHeaderStyle),
              ],
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(Icons.coffee_rounded, color: colors.primary),
              title: Text('Buy me a coffee', style: subheadingStyle),
              subtitle: Text(
                'Support Bifrost development on Ko-fi',
                style: subtextStyle,
              ),
              trailing: const Icon(Icons.open_in_new_rounded, size: 18),
              onTap: state._launchKofiUrl,
            ),
            const Divider(height: 24, thickness: 0.5),
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(Icons.description_rounded, color: colors.primary),
              title: Text('Licenses', style: subheadingStyle),
              subtitle: Text(
                'View licenses for Bifrost and its dependencies',
                style: subtextStyle,
              ),
              trailing: const Icon(Icons.chevron_right_rounded, size: 18),
              onTap: () {
                showLicensePage(
                  context: context,
                  applicationName: 'Bifrost',
                  applicationVersion: '1.0.0',
                  applicationLegalese: '© 2026 Arcade Labs',
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
