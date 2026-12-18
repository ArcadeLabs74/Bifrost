part of '../bifrost_setting_page.dart';

class _PreferencesSection extends StatelessWidget {
  const _PreferencesSection({required this.state});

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

    final bool largeText = MediaQuery.textScalerOf(context).scale(14) >= 21;

    return Card.filled(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: SizedBox.square(
                    dimension: 44,
                    child: Icon(
                      Icons.palette_outlined,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Appearance & motion', style: mainHeaderStyle),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Disable animations', style: subheadingStyle),
              subtitle: Text(
                'Reduce movement in screen transitions and controls.',
                style: subtextStyle,
              ),
              value: state._disableAnimations,
              onChanged: (bool value) {
                state._update(() {
                  state._disableAnimations = value;
                });
                state._saveSettingsQuietly();
              },
            ),
            const Divider(height: 24, thickness: 0.5),
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Run startup guide', style: subheadingStyle),
              subtitle: Text(
                'Configure storage and battery optimization settings',
                style: subtextStyle,
              ),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (BuildContext context) =>
                      const OnboardingBottomSheet(),
                ).then((_) => state._refreshPermissionStatus());
              },
            ),
            const Divider(height: 24, thickness: 0.5),
            Text('Appearance Theme', style: subheadingStyle),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: state._appTheme,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      labelText: 'Theme',
                      border: OutlineInputBorder(),
                    ),
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem<String>(
                        value: 'teal',
                        child: Text('Classic Teal'),
                      ),
                      DropdownMenuItem<String>(
                        value: 'main',
                        child: Text('Midnight Green'),
                      ),
                      DropdownMenuItem<String>(
                        value: 'tactical',
                        child: Text('Tactical HUD'),
                      ),
                      DropdownMenuItem<String>(
                        value: AppTheme.dynamicThemeId,
                        child: Text('Wallpaper colours'),
                      ),
                    ],
                    onChanged: (String? value) {
                      if (value != null) {
                        state._update(() {
                          state._appTheme = value;
                        });
                        state._saveSettingsQuietly();
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: state._getThemeColor(state._appTheme),
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.outline, width: 1.5),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              direction: largeText ? Axis.vertical : Axis.horizontal,
              showSelectedIcon: false,
              segments: const <ButtonSegment<String>>[
                ButtonSegment<String>(
                  value: 'dark',
                  icon: Icon(Icons.dark_mode_rounded),
                  label: Text('Dark'),
                ),
                ButtonSegment<String>(
                  value: 'light',
                  icon: Icon(Icons.light_mode_rounded),
                  label: Text('Light'),
                ),
                ButtonSegment<String>(
                  value: 'system',
                  icon: Icon(Icons.brightness_auto_rounded),
                  label: Text('System'),
                ),
              ],
              selected: <String>{state._themeMode},
              onSelectionChanged: (Set<String> selection) {
                state._update(() {
                  state._themeMode = selection.first;
                });
                state._saveSettingsQuietly();
              },
            ),
          ],
        ),
      ),
    );
  }
}
