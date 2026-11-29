part of '../server_players_page.dart';

class _AccessSectionGrid extends StatelessWidget {
  const _AccessSectionGrid({
    required this.whitelistCount,
    required this.opCount,
    required this.blacklistCount,
    required this.bannedIpCount,
    required this.onOpen,
  });

  final int whitelistCount;
  final int opCount;
  final int blacklistCount;
  final int bannedIpCount;
  final ValueChanged<PlayerAccessMode> onOpen;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 2.45,
      children: <Widget>[
        _AccessSectionTile(
          mode: PlayerAccessMode.whitelist,
          count: whitelistCount,
          onTap: () => onOpen(PlayerAccessMode.whitelist),
        ),
        _AccessSectionTile(
          mode: PlayerAccessMode.op,
          count: opCount,
          onTap: () => onOpen(PlayerAccessMode.op),
        ),
        _AccessSectionTile(
          mode: PlayerAccessMode.blacklist,
          count: blacklistCount,
          onTap: () => onOpen(PlayerAccessMode.blacklist),
        ),
        _AccessSectionTile(
          mode: PlayerAccessMode.bannedIp,
          count: bannedIpCount,
          onTap: () => onOpen(PlayerAccessMode.bannedIp),
        ),
      ],
    );
  }
}

class _AccessSectionTile extends StatefulWidget {
  const _AccessSectionTile({
    required this.mode,
    required this.count,
    required this.onTap,
  });

  final PlayerAccessMode mode;
  final int count;
  final VoidCallback onTap;

  @override
  State<_AccessSectionTile> createState() => _AccessSectionTileState();
}

class _AccessSectionTileState extends State<_AccessSectionTile> {
  double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    return AnimatedScale(
      scale: _scale,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutBack,
      child: Material(
        color: colors.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: InkWell(
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _scale = 0.95),
          onTapUp: (_) => setState(() => _scale = 1.0),
          onTapCancel: () => setState(() => _scale = 1.0),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    widget.mode.icon,
                    color: colors.onPrimaryContainer,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        widget.mode.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${widget.count} entries',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerProfilesSection extends StatelessWidget {
  const _PlayerProfilesSection({
    required this.players,
  });

  final List<PlayerRecord> players;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Players',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 10),
          if (players.isEmpty)
            const _Panel(
              child: Text(
                'No players found yet. Add a player in Whitelist, OP, or Blacklist to create a shortcut.',
              ),
            )
          else
            for (final PlayerRecord player in players)
              PlayerProfileCard(
                playerName: player.displayName,
                uuid: player.uuid,
                subtitle: player.hasUuid
                    ? 'Registered player'
                    : 'Name only: join once to link saved offline data',
              ),
        ],
      ),
    );
  }
}
