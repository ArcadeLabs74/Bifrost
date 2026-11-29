part of '../bifrost_setting_page.dart';

class _PermissionsSection extends StatelessWidget {
  const _PermissionsSection({required this.state});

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
                  Icons.system_security_update_warning_rounded,
                  color: colors.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text('System & Permissions', style: mainHeaderStyle),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Icon(
                  state._hasAllFilesAccess
                      ? Icons.check_circle_rounded
                      : Icons.warning_amber_rounded,
                  color: state._hasAllFilesAccess
                      ? colors.primary
                      : colors.error,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('Storage Access', style: subheadingStyle)),
                if (state._hasAllFilesAccess)
                  Text(
                    'Granted',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                else
                  TextButton(
                    onPressed: state._requestAllFilesAccess,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Grant'),
                  ),
              ],
            ),
            const Divider(height: 24, thickness: 0.5),
            Row(
              children: <Widget>[
                Icon(
                  state._isBatteryOptimizationIgnored
                      ? Icons.check_circle_rounded
                      : Icons.warning_amber_rounded,
                  color: state._isBatteryOptimizationIgnored
                      ? colors.primary
                      : colors.error,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('Battery Optimization', style: subheadingStyle),
                      const SizedBox(height: 2),
                      Text(
                        state._isBatteryOptimizationIgnored
                            ? 'Exempt (prevents server disconnection when phone sleeps)'
                            : 'Restricted (server may disconnect when phone sleeps)',
                        style: subtextStyle,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (state._isBatteryOptimizationIgnored)
                  Text(
                    'Exempt',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                else
                  TextButton(
                    onPressed: state._requestIgnoreBatteryOptimizations,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Exempt'),
                  ),
              ],
            ),
            if (state._isAggressiveOem &&
                !state._isBatteryOptimizationIgnored) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.errorContainer.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colors.error.withValues(alpha: 0.3),
                    width: 1.0,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(
                          Icons.warning_rounded,
                          color: colors.error,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${state._deviceManufacturer} Device Detected',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.error,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${state._deviceManufacturer} devices aggressively restrict background processes in sleep. To prevent server disconnection:\n'
                      '1. Tap "Go to App Info" below, go to "Battery" or "Battery usage", and choose "Unrestricted" or enable "Allow background activity".\n'
                      '2. In phone settings, go to "Battery" -> "More/Advanced settings" -> disable "Sleep standby optimization".',
                      style: subtextStyle.copyWith(
                        color: colors.onErrorContainer,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () async {
                        try {
                          await state._batteryOptimizationService
                              .openAppDetailsSettings();
                        } catch (e) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(describeError(e))),
                          );
                        }
                      },
                      icon: const Icon(Icons.info_outline_rounded, size: 16),
                      label: const Text('Go to App Info'),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
