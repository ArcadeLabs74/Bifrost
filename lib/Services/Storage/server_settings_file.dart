import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

/// Per-server settings stored in `<server folder>/bifrost_settings.json`.
///
/// Keeping them in the server's own folder means they move, rename and get
/// deleted together with the server, instead of living in SharedPreferences
/// under a key derived from the server. `ServerPreferences` and
/// `SettingsRepository` read and write through this; nothing else should.
///
/// The file is a flat JSON object. Key names match the old SharedPreferences
/// key prefixes (`gdrive_file_id`, `discord_webhook_url`, …), see
/// [ServerSettingsKeys]. Player UUIDs are one nested map,
/// `known_player_uuids: {lowercase name: uuid}`.
///
/// The file is not part of a world zip, so Drive uploads never include
/// settings such as the Discord webhook.
class ServerSettingsFile {
  const ServerSettingsFile._();

  static const String fileName = 'bifrost_settings.json';

  /// Last known contents per server folder. Also keeps values for folders
  /// that can't be written (tests with fake paths), for this app session.
  static final Map<String, Map<String, Object?>> _cache =
      <String, Map<String, Object?>>{};

  /// Serialises reads and writes per folder.
  static final Map<String, Future<void>> _locks = <String, Future<void>>{};

  static File _fileFor(String serverPath) =>
      File(path.join(serverPath, fileName));

  /// A copy of the settings for [serverPath] (empty if there are none).
  static Future<Map<String, Object?>> read(String serverPath) {
    return _locked(serverPath, () async {
      return Map<String, Object?>.of(await _load(serverPath));
    });
  }

  /// Changes the settings for [serverPath] and saves them.
  static Future<void> update(
    String serverPath,
    void Function(Map<String, Object?> settings) change,
  ) {
    return _locked(serverPath, () async {
      final Map<String, Object?> settings = await _load(serverPath);
      change(settings);
      await _save(serverPath, settings);
    });
  }

  /// Deletes the settings file for [serverPath].
  static Future<void> delete(String serverPath) {
    return _locked(serverPath, () async {
      _cache.remove(serverPath);
      final File file = _fileFor(serverPath);
      try {
        if (await file.exists()) {
          await file.delete();
        }
      } on FileSystemException catch (error) {
        debugPrint('Could not delete $fileName: $error');
      }
    });
  }

  /// Forgets cached contents for [serverPath], e.g. after the folder moved.
  static void evict(String serverPath) => _cache.remove(serverPath);

  @visibleForTesting
  static void clearCache() {
    _cache.clear();
    _locks.clear();
  }

  static Future<Map<String, Object?>> _load(String serverPath) async {
    final Map<String, Object?>? cached = _cache[serverPath];
    if (cached != null) {
      return cached;
    }
    Map<String, Object?> settings = <String, Object?>{};
    final File file = _fileFor(serverPath);
    try {
      if (await file.exists()) {
        final Object? decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          settings = Map<String, Object?>.of(decoded);
        }
      }
    } on FormatException catch (error) {
      // Keep the broken file for inspection and start fresh; settings are
      // convenience data, not world data.
      debugPrint('Ignoring unreadable $fileName in $serverPath: $error');
    } on FileSystemException catch (error) {
      debugPrint('Could not read $fileName in $serverPath: $error');
    }
    _cache[serverPath] = settings;
    return settings;
  }

  /// Writes atomically (temp file + rename). If the folder doesn't exist
  /// the values stay cached for this session only.
  static Future<void> _save(String serverPath, Map<String, Object?> settings) async {
    _cache[serverPath] = settings;
    if (!await Directory(serverPath).exists()) {
      return;
    }
    final File file = _fileFor(serverPath);
    final File temp = File('${file.path}.tmp');
    try {
      await temp.writeAsString(
        const JsonEncoder.withIndent('  ').convert(settings),
        flush: true,
      );
      await temp.rename(file.path);
    } on FileSystemException catch (error) {
      debugPrint('Could not save $fileName in $serverPath: $error');
    }
  }

  static Future<T> _locked<T>(String serverPath, Future<T> Function() action) {
    final Future<void> previous = _locks[serverPath] ?? Future<void>.value();
    final Completer<void> done = Completer<void>();
    _locks[serverPath] = done.future;
    return previous.then((_) => action()).whenComplete(() {
      done.complete();
      if (identical(_locks[serverPath], done.future)) {
        _locks.remove(serverPath);
      }
    });
  }
}

/// Key names inside `bifrost_settings.json`. They equal the old
/// SharedPreferences key prefixes, which makes migration a straight copy.
class ServerSettingsKeys {
  const ServerSettingsKeys._();

  static const String knownPlayers = 'known_players';
  static const String knownPlayerUuids = 'known_player_uuids';

  static const String driveLastSync = 'gdrive_last_sync';
  static const String driveFileId = 'gdrive_file_id';
  static const String driveIsReceived = 'gdrive_is_received';
  static const String driveOwnerEmail = 'gdrive_owner_email';
  static const String driveAutoSync = 'gdrive_autosync';
  static const String driveLastVerified = 'gdrive_last_verified';
  static const String driveVersion = 'gdrive_version';
  static const String driveType = 'gdrive_type';

  static const String discordEnabled = 'discord_enabled';
  static const String discordWebhookUrl = 'discord_webhook_url';
  static const String discordCreatorName = 'discord_creator_name';
  static const String discordNotifyStart = 'discord_notify_on_start';
  static const String discordNotifyStop = 'discord_notify_on_stop';
  static const String discordNotifySync = 'discord_notify_on_sync';

  /// Every plain (non-nested) key, in the order used for migration.
  static const List<String> plain = <String>[
    knownPlayers,
    driveLastSync,
    driveFileId,
    driveIsReceived,
    driveOwnerEmail,
    driveAutoSync,
    driveLastVerified,
    driveVersion,
    driveType,
    discordEnabled,
    discordWebhookUrl,
    discordCreatorName,
    discordNotifyStart,
    discordNotifyStop,
    discordNotifySync,
  ];

  /// Prefix of the old per-player UUID keys
  /// (`known_player_uuid_<server key>_<name>`).
  static const String legacyUuidPrefix = 'known_player_uuid';
}
