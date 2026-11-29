part of '../server_page.dart';

class _HeroPanel extends StatelessWidget {
  const _HeroPanel({required this.server});

  final BifrostServer server;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 3000),
      builder: (BuildContext context, double value, Widget? child) {
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: <Color>[
                colors.primaryContainer,
                colors.tertiaryContainer,
              ],
              begin: Alignment(-1.0 + value * 0.4, -1.0),
              end: Alignment(1.0 - value * 0.4, 1.0),
            ),
            borderRadius: BorderRadius.circular(28),
          ),
          child: child,
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            Icons.storage_rounded,
            size: 32,
            color: colors.onPrimaryContainer,
          ),
          const SizedBox(height: 10),
          Text(
            server.name,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
              color: colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${server.type} • ${server.version}',
            style: theme.textTheme.titleMedium?.copyWith(
              color: colors.onPrimaryContainer.withValues(alpha: 0.78),
            ),
          ),
        ],
      ),
    );
  }
}

class _LocalNetworkPanel extends StatelessWidget {
  const _LocalNetworkPanel({
    required this.isLoading,
    required this.ipAddress,
  });

  final bool isLoading;
  final String? ipAddress;

  static const int _minecraftPort = 25565;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final String? address =
        ipAddress == null ? null : '${ipAddress!}:$_minecraftPort';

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
              Icons.wifi_tethering_rounded,
              color: colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Local Network Address',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  isLoading
                      ? 'Finding device IP...'
                      : address ?? 'No LAN IP found. Connect to Wi-Fi.',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: address == null ? colors.onSurfaceVariant : null,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            onPressed: address == null
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: address));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Copied $address')),
                      );
                    }
                  },
            icon: const Icon(Icons.copy_rounded),
            tooltip: 'Copy LAN address',
          ),
        ],
      ),
    );
  }
}

class _ServerDetailsPanel extends StatelessWidget {
  const _ServerDetailsPanel({
    required this.server,
    required this.serverManager,
  });

  final BifrostServer server;
  final ServerManagerService serverManager;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    final int memoryMb = serverManager.memoryUsageFor(server.path);
    final String ramText = server.isOnline
        ? (memoryMb > 0 ? '$memoryMb MB' : 'Querying...')
        : 'Offline';

    final List<String> onlinePlayers = serverManager.onlinePlayersFor(server.path);
    final String playersText = server.isOnline
        ? (onlinePlayers.isEmpty
            ? '0 online'
            : '${onlinePlayers.length} online (${onlinePlayers.join(", ")})')
        : 'Offline';

    Widget buildItem(IconData icon, String label, String value) {
      return Row(
        children: <Widget>[
          Icon(icon, size: 18, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontSize: 10,
                  ),
                ),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      );
    }

    final bool isWide = MediaQuery.sizeOf(context).width > 600;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (isWide)
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    children: <Widget>[
                      buildItem(Icons.dns_rounded, 'Server Type', server.type),
                      const SizedBox(height: 10),
                      buildItem(Icons.groups_rounded, 'Players Online', playersText),
                      const SizedBox(height: 10),
                      buildItem(Icons.speed_rounded, 'RAM Usage', ramText),
                      const SizedBox(height: 10),
                      buildItem(Icons.power_settings_new_rounded, 'Runtime State', server.status),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    children: <Widget>[
                      buildItem(Icons.new_releases_rounded, 'Version', server.version),
                      const SizedBox(height: 10),
                      buildItem(Icons.memory_rounded, 'Allocated RAM', server.memoryLabel),
                      const SizedBox(height: 10),
                      buildItem(Icons.terminal_rounded, 'Console', server.consoleLabel),
                      const SizedBox(height: 10),
                      const SizedBox(height: 28), // Spacer to align bottom row
                    ],
                  ),
                ),
              ],
            )
          else
            Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(child: buildItem(Icons.dns_rounded, 'Type', server.type)),
                    const SizedBox(width: 10),
                    Expanded(child: buildItem(Icons.new_releases_rounded, 'Version', server.version)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(child: buildItem(Icons.groups_rounded, 'Players', playersText)),
                    const SizedBox(width: 10),
                    Expanded(child: buildItem(Icons.memory_rounded, 'Allocated RAM', server.memoryLabel)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(child: buildItem(Icons.speed_rounded, 'RAM Usage', ramText)),
                    const SizedBox(width: 10),
                    Expanded(child: buildItem(Icons.terminal_rounded, 'Console', server.consoleLabel)),
                  ],
                ),
                const SizedBox(height: 12),
                buildItem(Icons.power_settings_new_rounded, 'Runtime State', server.status),
              ],
            ),
          const Divider(height: 20),
          Row(
            children: <Widget>[
              Icon(Icons.folder_rounded, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Path',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontSize: 10,
                      ),
                    ),
                    SelectableText(
                      server.path,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.isOnline,
  });

  final String label;
  final bool isOnline;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Semantics(
      label: 'Status: $label',
      excludeSemantics: true,
      child: AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(
        color:
            isOnline ? colors.primaryContainer : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            color: isOnline
                ? colors.onPrimaryContainer
                : colors.onSurfaceVariant,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ),
    );
  }
}
