import 'package:bifrost/Components/expressive_motion.dart';
import 'package:bifrost/Components/readable_width.dart';
import 'package:bifrost/Components/inline_error_panel.dart';
import 'package:bifrost/Components/responsive_tile_group.dart';
import 'package:bifrost/Utils/error_text.dart';
import 'package:bifrost/Components/server_navigation_drawer.dart';
import 'package:bifrost/Components/player_profile_card.dart';
import 'package:bifrost/Models/bifrost_server.dart';
import 'package:bifrost/Models/player_record.dart';
import 'package:bifrost/Services/server_manager_service.dart';
import 'package:bifrost/Services/server_storage_service.dart';
import 'package:bifrost/Components/material_compat.dart';

part 'server_players_page/sections.dart';
part 'server_players_page/player_access_list_page.dart';

class ServerPlayersPage extends StatefulWidget {
  const ServerPlayersPage({
    super.key,
    required this.serverPath,
    required this.serverManager,
  });

  final String serverPath;
  final ServerManagerService serverManager;

  @override
  State<ServerPlayersPage> createState() => _ServerPlayersPageState();
}

class _ServerPlayersPageState extends State<ServerPlayersPage> {
  bool _isLoading = false;
  Map<String, List<String>> _lists = const <String, List<String>>{};
  List<PlayerRecord> _playerRecords = const <PlayerRecord>[];
  String? _message;

  @override
  void initState() {
    super.initState();
    widget.serverManager.addListener(_refresh);
    _loadLists();
  }

  void _refresh() {
    if (mounted) {
      setState(() {});
    }
  }

  /// Back to this server's dashboard, which is always underneath sections.
  void _goHome() {
    Navigator.of(context).maybePop();
  }

  Future<void> _loadLists() async {
    if (!mounted || _isLoading) return;
    final BifrostServer? server = widget.serverManager.serverByPath(
      widget.serverPath,
    );
    if (server == null) {
      return;
    }

    setState(() => _isLoading = true);
    try {
      final Map<String, List<String>> lists = await widget.serverManager
          .readPlayerAccessLists(server);
      final List<PlayerRecord> playerRecords = await widget.serverManager
          .readPlayerRecords(server);
      if (!mounted) {
        return;
      }
      setState(() {
        _lists = lists;
        _playerRecords = playerRecords;
        _isLoading = false;
        _message = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _message = describeError(error);
      });
    }
  }

  @override
  void dispose() {
    widget.serverManager.removeListener(_refresh);
    super.dispose();
  }

  List<PlayerRecord> _knownPlayersFrom(Map<String, List<String>> lists) {
    final Map<String, PlayerRecord> players = <String, PlayerRecord>{};
    void addRecord(PlayerRecord record) {
      if (!record.hasName && !record.hasUuid) {
        return;
      }
      final String key = record.normalizedKey;
      final PlayerRecord? existing = players[key];
      players[key] = existing == null ? record : existing.merge(record);
    }

    for (final String key in <String>['whitelist', 'ops', 'bannedPlayers']) {
      for (final String value in lists[key] ?? const <String>[]) {
        if (value.trim().isNotEmpty) {
          addRecord(PlayerRecord(name: value.trim(), source: key));
        }
      }
    }
    for (final PlayerRecord record in _playerRecords) {
      addRecord(record);
    }
    for (final String player in widget.serverManager.knownPlayersFor(widget.serverPath)) {
      addRecord(PlayerRecord(name: player, source: 'console'));
    }
    return players.values.toList()..sort(
      (PlayerRecord a, PlayerRecord b) =>
          a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final BifrostServer? server = widget.serverManager.serverByPath(
      widget.serverPath,
    );

    if (server == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Players')),
        body: ReadableWidth(child: const Center(child: Text('Server no longer exists.'))),
      );
    }

    return Scaffold(
      endDrawer: ServerNavigationDrawer(
        server: server,
        selectedIndex: ServerDrawerIndex.players,
        serverManager: widget.serverManager,
      ),
      appBar: AppBar(
        leading: IconButton(
          onPressed: _goHome,
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back to server dashboard',
        ),
        title: Text('${server.name} Players'),
        actions: <Widget>[
          IconButton(
            onPressed: _isLoading ? null : _loadLists,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh lists',
          ),
          Builder(
            builder: (BuildContext context) {
              return IconButton(
                onPressed: () {
                  Scaffold.of(context).openEndDrawer();
                },
                icon: const Icon(Icons.menu_rounded),
                tooltip: 'Server menu',
              );
            },
          ),
        ],
      ),
      body: ReadableWidth(child: _isLoading && _message == null && _lists.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadLists,
              child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              children: <Widget>[
                if (_message case final String message) ...<Widget>[
                  InlineErrorPanel(
                    message: 'Couldn’t load players. $message',
                    onRetry: _isLoading ? null : _loadLists,
                  ),
                  const SizedBox(height: 10),
                ],
                _AccessSectionGrid(
                  whitelistCount: _lists['whitelist']?.length ?? 0,
                  opCount: _lists['ops']?.length ?? 0,
                  blacklistCount: _lists['bannedPlayers']?.length ?? 0,
                  bannedIpCount: _lists['bannedIps']?.length ?? 0,
                  onOpen: (PlayerAccessMode mode) async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<PlayerAccessListPage>(
                        builder: (BuildContext context) {
                          return PlayerAccessListPage(
                            mode: mode,
                            serverPath: server.path,
                            serverManager: widget.serverManager,
                          );
                        },
                      ),
                    );
                    await _loadLists();
                  },
                ),
                _PlayerProfilesSection(
                  players: _knownPlayersFrom(_lists),
                ),
              ],
            ))),
    );
  }
}

enum PlayerAccessMode {
  whitelist,
  op,
  blacklist,
  bannedIp;

  String get title {
    return switch (this) {
      PlayerAccessMode.whitelist => 'Whitelist',
      PlayerAccessMode.op => 'OP',
      PlayerAccessMode.blacklist => 'Blacklist',
      PlayerAccessMode.bannedIp => 'Banned IP',
    };
  }

  String get storageKey {
    return switch (this) {
      PlayerAccessMode.whitelist => 'whitelist',
      PlayerAccessMode.op => 'ops',
      PlayerAccessMode.blacklist => 'bannedPlayers',
      PlayerAccessMode.bannedIp => 'bannedIps',
    };
  }

  String get hint {
    return this == PlayerAccessMode.bannedIp ? 'IP address' : 'Player name';
  }

  IconData get icon {
    return switch (this) {
      PlayerAccessMode.whitelist => Icons.person_add_alt_1_rounded,
      PlayerAccessMode.op => Icons.admin_panel_settings_rounded,
      PlayerAccessMode.blacklist => Icons.person_off_rounded,
      PlayerAccessMode.bannedIp => Icons.public_off_rounded,
    };
  }

  String addCommand(String value) {
    return switch (this) {
      PlayerAccessMode.whitelist => 'whitelist add $value',
      PlayerAccessMode.op => 'op $value',
      PlayerAccessMode.blacklist => 'ban $value',
      PlayerAccessMode.bannedIp => 'ban-ip $value',
    };
  }

  String removeCommand(String value) {
    return switch (this) {
      PlayerAccessMode.whitelist => 'whitelist remove $value',
      PlayerAccessMode.op => 'deop $value',
      PlayerAccessMode.blacklist => 'pardon $value',
      PlayerAccessMode.bannedIp => 'pardon-ip $value',
    };
  }
}
