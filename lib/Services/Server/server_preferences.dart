import 'package:bifrost/Services/Server/server_keys.dart';
import 'package:bifrost/Services/Storage/server_settings_file.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What Bifrost remembers about a server's Google Drive backup file.
class DriveLink {
  const DriveLink({
    this.fileId,
    this.lastSync,
    this.isReceived = false,
    this.ownerEmail,
    this.lastVerified,
    this.cloudVersion,
    this.cloudType,
  });

  final String? fileId;
  final DateTime? lastSync;

  /// The file belongs to someone else, who shared it with this account.
  final bool isReceived;
  final String? ownerEmail;

  /// When the link was last confirmed against Drive.
  final DateTime? lastVerified;

  /// Minecraft version and server type recorded in the Drive file.
  final String? cloudVersion;
  final String? cloudType;

  bool get hasLink => fileId != null || lastSync != null;
}

/// All per-server values Bifrost remembers, in one place.
///
/// They live in each server's `bifrost_settings.json` (see
/// [ServerSettingsFile]), so they move and get deleted with the folder.
/// Only [lastStartedServerPathKey] is app-wide and stays in
/// SharedPreferences.
///
/// Older versions kept everything in SharedPreferences under keys ending in
/// the server's path or stable id. [adoptStableKeys], called for every server
/// on load, moves those into the file once.
class ServerPreferences {
  const ServerPreferences();

  static const String lastStartedServerPathKey = 'last_started_server_path';

  // ----------------------------------------------------- legacy key names
  //
  // Where older versions stored each value in SharedPreferences. Only used
  // for migration; the suffix is `ServerKeys.of(serverPath)`.

  static String knownPlayersKey(String serverPath) =>
      'known_players_${ServerKeys.of(serverPath)}';

  static String knownPlayerUuidKey(String serverPath, String playerName) =>
      'known_player_uuid_${ServerKeys.of(serverPath)}_${playerName.trim().toLowerCase()}';

  static String driveFileIdKey(String serverPath) =>
      'gdrive_file_id_${ServerKeys.of(serverPath)}';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  static Future<Map<String, Object?>> _read(String serverPath) =>
      ServerSettingsFile.read(serverPath);

  static Future<void> _update(
    String serverPath,
    void Function(Map<String, Object?> settings) change,
  ) =>
      ServerSettingsFile.update(serverPath, change);

  static void _setOrRemove(Map<String, Object?> settings, String key, Object? value) {
    if (value == null) {
      settings.remove(key);
    } else {
      settings[key] = value;
    }
  }

  static String? _string(Map<String, Object?> settings, String key) {
    final Object? value = settings[key];
    return value is String ? value : null;
  }

  // ------------------------------------------------- last started server

  Future<String?> loadLastStartedServerPath() async {
    return (await _prefs).getString(lastStartedServerPathKey);
  }

  Future<void> saveLastStartedServerPath(String serverPath) async {
    await (await _prefs).setString(lastStartedServerPathKey, serverPath);
  }

  Future<void> clearLastStartedServerPath() async {
    await (await _prefs).remove(lastStartedServerPathKey);
  }

  // -------------------------------------------------------- known players

  /// Saved player names for a server, trimmed, de-duplicated and sorted.
  Future<List<String>> loadKnownPlayers(String serverPath) async {
    final Object? stored = (await _read(serverPath))[ServerSettingsKeys.knownPlayers];
    return _cleanSorted(stored is List ? stored.whereType<String>() : const <String>[]);
  }

  /// Merges [players] into the saved list (never removes names).
  Future<void> mergeKnownPlayers(String serverPath, Iterable<String> players) async {
    if (players.isEmpty) {
      return;
    }
    await _update(serverPath, (Map<String, Object?> settings) {
      final Object? existing = settings[ServerSettingsKeys.knownPlayers];
      settings[ServerSettingsKeys.knownPlayers] = _cleanSorted(<String>[
        if (existing is List) ...existing.whereType<String>(),
        ...players,
      ]);
    });
  }

  Future<String?> loadPlayerUuid(String serverPath, String playerName) async {
    final Object? uuids = (await _read(serverPath))[ServerSettingsKeys.knownPlayerUuids];
    if (uuids is! Map) {
      return null;
    }
    final Object? uuid = uuids[playerName.trim().toLowerCase()];
    return uuid is String ? uuid : null;
  }

  Future<void> savePlayerUuid(
    String serverPath,
    String playerName,
    String uuid,
  ) async {
    if (playerName.trim().isEmpty || uuid.trim().isEmpty) {
      return;
    }
    await _update(serverPath, (Map<String, Object?> settings) {
      final Object? existing = settings[ServerSettingsKeys.knownPlayerUuids];
      settings[ServerSettingsKeys.knownPlayerUuids] = <String, Object?>{
        if (existing is Map) ...existing.cast<String, Object?>(),
        playerName.trim().toLowerCase(): uuid.trim(),
      };
    });
  }

  // --------------------------------------------------------- Google Drive

  Future<DateTime?> loadLastSyncTime(String serverPath) async {
    final String? value = _string(await _read(serverPath), ServerSettingsKeys.driveLastSync);
    return value == null ? null : DateTime.tryParse(value);
  }

  Future<bool> isAutoSyncEnabled(String serverPath) async {
    return (await _read(serverPath))[ServerSettingsKeys.driveAutoSync] == true;
  }

  Future<void> setAutoSyncEnabled(String serverPath, bool enabled) async {
    await _update(serverPath, (Map<String, Object?> settings) {
      settings[ServerSettingsKeys.driveAutoSync] = enabled;
    });
  }

  Future<DriveLink> loadDriveLink(String serverPath) async {
    final Map<String, Object?> settings = await _read(serverPath);
    final String? lastSync = _string(settings, ServerSettingsKeys.driveLastSync);
    final Object? lastVerified = settings[ServerSettingsKeys.driveLastVerified];
    return DriveLink(
      fileId: _string(settings, ServerSettingsKeys.driveFileId),
      lastSync: lastSync == null ? null : DateTime.tryParse(lastSync),
      isReceived: settings[ServerSettingsKeys.driveIsReceived] == true,
      ownerEmail: _string(settings, ServerSettingsKeys.driveOwnerEmail),
      lastVerified: lastVerified is int
          ? DateTime.fromMillisecondsSinceEpoch(lastVerified)
          : null,
      cloudVersion: _string(settings, ServerSettingsKeys.driveVersion),
      cloudType: _string(settings, ServerSettingsKeys.driveType),
    );
  }

  /// Saves the Drive file this server is linked to, as confirmed on Drive.
  Future<void> saveDriveLink(
    String serverPath, {
    required String fileId,
    required bool isReceived,
    required String ownerEmail,
    String? cloudVersion,
    String? cloudType,
  }) async {
    await _update(serverPath, (Map<String, Object?> settings) {
      settings[ServerSettingsKeys.driveFileId] = fileId;
      settings[ServerSettingsKeys.driveIsReceived] = isReceived;
      settings[ServerSettingsKeys.driveOwnerEmail] = ownerEmail;
      _setOrRemove(settings, ServerSettingsKeys.driveVersion, cloudVersion);
      _setOrRemove(settings, ServerSettingsKeys.driveType, cloudType);
    });
  }

  /// Forgets the Drive file (it was confirmed deleted). Keeps the last sync
  /// time and auto-sync setting.
  Future<void> clearDriveLink(String serverPath) async {
    await _update(serverPath, (Map<String, Object?> settings) {
      for (final String key in <String>[
        ServerSettingsKeys.driveFileId,
        ServerSettingsKeys.driveIsReceived,
        ServerSettingsKeys.driveOwnerEmail,
        ServerSettingsKeys.driveVersion,
        ServerSettingsKeys.driveType,
      ]) {
        settings.remove(key);
      }
    });
  }

  Future<void> markDriveLinkVerified(String serverPath, DateTime when) async {
    await _update(serverPath, (Map<String, Object?> settings) {
      settings[ServerSettingsKeys.driveLastVerified] = when.millisecondsSinceEpoch;
    });
  }

  Future<String?> loadDriveFileId(String serverPath) async {
    return _string(await _read(serverPath), ServerSettingsKeys.driveFileId);
  }

  /// Records a successful upload of this server's world.
  ///
  /// [currentUserEmail] becomes the owner unless the world was originally
  /// received from someone else.
  Future<void> recordUpload({
    required String serverPath,
    required String fileId,
    required DateTime syncedAt,
    String? currentUserEmail,
  }) async {
    await _update(serverPath, (Map<String, Object?> settings) {
      settings[ServerSettingsKeys.driveLastSync] = syncedAt.toIso8601String();
      settings[ServerSettingsKeys.driveFileId] = fileId;
      final bool wasReceived = settings[ServerSettingsKeys.driveIsReceived] == true;
      settings[ServerSettingsKeys.driveIsReceived] = wasReceived;
      if (!wasReceived && currentUserEmail != null) {
        settings[ServerSettingsKeys.driveOwnerEmail] = currentUserEmail;
      }
    });
  }

  /// Records a successful download of a world into this server.
  Future<void> recordDownload({
    required String serverPath,
    required String fileId,
    required DateTime syncedAt,
    required bool isReceived,
    String? ownerEmail,
  }) async {
    await _update(serverPath, (Map<String, Object?> settings) {
      settings[ServerSettingsKeys.driveLastSync] = syncedAt.toIso8601String();
      settings[ServerSettingsKeys.driveFileId] = fileId;
      settings[ServerSettingsKeys.driveIsReceived] = isReceived;
      if (ownerEmail != null) {
        settings[ServerSettingsKeys.driveOwnerEmail] = ownerEmail;
      }
    });
  }

  // ------------------------------------------------------------ migration

  /// After a server folder was moved from [oldPath] to [newPath]. The
  /// settings file moved with the folder, so only the app-wide "last
  /// started" pointer needs updating.
  Future<void> moveServer(String oldPath, String newPath) async {
    if (oldPath == newPath || oldPath.trim().isEmpty) {
      return;
    }
    ServerSettingsFile.evict(oldPath);
    ServerSettingsFile.evict(newPath);
    final SharedPreferences prefs = await _prefs;
    if (prefs.getString(lastStartedServerPathKey) == oldPath) {
      await prefs.setString(lastStartedServerPathKey, newPath);
    }
  }

  /// One-time migration, safe to call on every load: moves values that older
  /// versions saved in SharedPreferences (under the folder path or the
  /// server's stable id) into its settings file, then removes them. Values
  /// already in the file win.
  Future<void> adoptStableKeys(String serverPath) async {
    final SharedPreferences prefs = await _prefs;
    final Set<String> suffixes = <String>{serverPath, ServerKeys.of(serverPath)}
      ..removeWhere((String key) => key.trim().isEmpty);
    final Map<String, Object> plain = <String, Object>{};
    final Map<String, String> uuids = <String, String>{};
    final List<String> migratedKeys = <String>[];

    for (final String key in prefs.getKeys()) {
      for (final String suffix in suffixes) {
        final String uuidPrefix = '${ServerSettingsKeys.legacyUuidPrefix}_${suffix}_';
        if (key.startsWith(uuidPrefix)) {
          final Object? value = prefs.get(key);
          if (value is String) {
            uuids.putIfAbsent(key.substring(uuidPrefix.length), () => value);
          }
          migratedKeys.add(key);
          break;
        }
        final String? name = ServerSettingsKeys.plain
            .where((String name) => key == '${name}_$suffix')
            .firstOrNull;
        if (name != null) {
          final Object? value = prefs.get(key);
          if (value != null) {
            plain.putIfAbsent(name, () => value);
          }
          migratedKeys.add(key);
          break;
        }
      }
    }
    if (migratedKeys.isEmpty) {
      return;
    }

    await _update(serverPath, (Map<String, Object?> settings) {
      plain.forEach((String name, Object value) {
        settings.putIfAbsent(name, () => value);
      });
      if (uuids.isNotEmpty) {
        final Object? existing = settings[ServerSettingsKeys.knownPlayerUuids];
        settings[ServerSettingsKeys.knownPlayerUuids] = <String, Object?>{
          ...uuids,
          if (existing is Map) ...existing.cast<String, Object?>(),
        };
      }
    });
    for (final String key in migratedKeys) {
      await prefs.remove(key);
    }
  }

  // -------------------------------------------------------------- cleanup

  /// Removes every saved value for [serverPath] when a server is deleted:
  /// its settings file, anything older versions left in SharedPreferences,
  /// and the "last started" pointer if it points here.
  ///
  /// Without this, a new server created later at the same path (same name)
  /// would inherit the old server's Drive file and overwrite its backup.
  Future<void> clearServer(String serverPath) async {
    if (serverPath.trim().isEmpty) {
      return;
    }
    await ServerSettingsFile.delete(serverPath);
    final SharedPreferences prefs = await _prefs;
    final String serverKey = ServerKeys.of(serverPath);
    final String suffix = '_$serverKey';
    final String uuidPrefix = 'known_player_uuid_${serverKey}_';
    final List<String> keys = prefs
        .getKeys()
        .where((String key) => key.endsWith(suffix) || key.startsWith(uuidPrefix))
        .toList();
    for (final String key in keys) {
      await prefs.remove(key);
    }
    if (prefs.getString(lastStartedServerPathKey) == serverPath) {
      await prefs.remove(lastStartedServerPathKey);
    }
  }

  static List<String> _cleanSorted(Iterable<String> players) {
    return players
        .map((String player) => player.trim())
        .where((String player) => player.isNotEmpty)
        .toSet()
        .toList()
      ..sort((String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }
}
