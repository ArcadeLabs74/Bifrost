import 'dart:convert';
import 'dart:io';

import 'package:bifrost/Models/player_record.dart';
import 'package:bifrost/Services/server_storage_service.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

/// Whitelist, ops and ban files, plus discovering which players have
/// played on a server.
class PlayerListStore {
  const PlayerListStore();

  Future<Map<String, List<String>>> readPlayerAccessLists(
    String serverPath,
  ) async {
    return <String, List<String>>{
      'whitelist': await _readJsonListValues(
        File(path.join(serverPath, 'whitelist.json')),
        valueKey: 'name',
      ),
      'ops': await _readJsonListValues(
        File(path.join(serverPath, 'ops.json')),
        valueKey: 'name',
      ),
      'bannedPlayers': await _readJsonListValues(
        File(path.join(serverPath, 'banned-players.json')),
        valueKey: 'name',
      ),
      'bannedIps': await _readJsonListValues(
        File(path.join(serverPath, 'banned-ips.json')),
        valueKey: 'ip',
      ),
    };
  }

  Future<List<String>> _readJsonListValues(
    File file, {
    required String valueKey,
  }) async {
    try {
      if (!await file.exists()) {
        return <String>[];
      }

      final String content = await file.readAsString();
      if (content.trim().isEmpty) {
        return <String>[];
      }

      final Object? decoded = jsonDecode(content);
      if (decoded is! List<dynamic>) {
        return <String>[];
      }

      final List<String> values = <String>[];
      for (final Object? item in decoded) {
        if (item is! Map<String, dynamic>) {
          continue;
        }
        final String? value = item[valueKey] as String?;
        if (value != null && value.trim().isNotEmpty) {
          values.add(value.trim());
        }
      }
      values.sort(
        (String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()),
      );
      return values;
    } on FileSystemException {
      return <String>[];
    } on FormatException {
      return <String>[];
    }
  }

  /// Reads a player list file. A missing or empty file is an empty list.
  /// A file that exists but can't be parsed throws, so callers never
  /// overwrite a list they couldn't read.
  Future<List<dynamic>> _readPlayerAccessList(File file) async {
    if (!await file.exists()) {
      return <dynamic>[];
    }
    final String fileName = path.basename(file.path);
    try {
      final String content = await file.readAsString();
      if (content.trim().isEmpty) {
        return <dynamic>[];
      }
      final Object? decoded = jsonDecode(content);
      if (decoded is List<dynamic>) {
        return decoded;
      }
      throw FormatException('expected a JSON list', content);
    } on FileSystemException catch (error) {
      throw ServerStorageException('Unable to read $fileName: ${error.message}');
    } on FormatException {
      throw ServerStorageException(
        '$fileName is not valid JSON, so it was left unchanged. '
        'Fix or delete the file, then try again.',
      );
    }
  }

  Future<void> _writePlayerAccessList(File file, List<dynamic> list) async {
    try {
      await file.writeAsString(const JsonEncoder.withIndent('  ').convert(list));
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to write ${path.basename(file.path)}: ${error.message}',
      );
    }
  }

  /// Adds a player (or IP) to a list file while the server is stopped.
  ///
  /// For name-based lists pass the player's [uuid]. Minecraft ignores
  /// entries whose UUID is missing or invalid, so an entry without one would
  /// silently have no effect.
  Future<void> addPlayerAccessEntryOffline({
    required String serverPath,
    required String storageKey,
    required String value,
    String? uuid,
  }) async {
    final File file = _getPlayerAccessFile(serverPath, storageKey);
    final String valueKey = storageKey == 'bannedIps' ? 'ip' : 'name';

    final List<dynamic> list = await _readPlayerAccessList(file);

    final bool exists = list.any((dynamic item) {
      if (item is Map<String, dynamic>) {
        return (item[valueKey] as String?)?.toLowerCase() == value.toLowerCase();
      }
      return false;
    });

    if (!exists) {
      final Map<String, dynamic> entry = <String, dynamic>{};
      if (storageKey == 'bannedIps') {
        entry['ip'] = value;
        entry['created'] = DateTime.now().toString();
        entry['source'] = 'Bifrost';
        entry['expires'] = 'forever';
        entry['reason'] = 'Banned by admin';
      } else {
        entry['uuid'] = uuid ?? '';
        entry['name'] = value;
        if (storageKey == 'ops') {
          entry['level'] = 4;
          entry['bypassesPlayerLimit'] = false;
        } else if (storageKey == 'bannedPlayers') {
          entry['created'] = DateTime.now().toString();
          entry['source'] = 'Bifrost';
          entry['expires'] = 'forever';
          entry['reason'] = 'Banned by admin';
        }
      }
      list.add(entry);
      await _writePlayerAccessList(file, list);
    }
  }

  Future<void> removePlayerAccessEntryOffline({
    required String serverPath,
    required String storageKey,
    required String value,
  }) async {
    final File file = _getPlayerAccessFile(serverPath, storageKey);
    final String valueKey = storageKey == 'bannedIps' ? 'ip' : 'name';

    if (!await file.exists()) {
      return;
    }

    final List<dynamic> list = await _readPlayerAccessList(file);
    final int before = list.length;
    list.removeWhere((dynamic item) {
      if (item is Map<String, dynamic>) {
        return (item[valueKey] as String?)?.toLowerCase() == value.toLowerCase();
      }
      return false;
    });

    if (list.length != before) {
      await _writePlayerAccessList(file, list);
    }
  }

  File _getPlayerAccessFile(String serverPath, String storageKey) {
    return switch (storageKey) {
      'whitelist' => File(path.join(serverPath, 'whitelist.json')),
      'ops' => File(path.join(serverPath, 'ops.json')),
      'bannedPlayers' => File(path.join(serverPath, 'banned-players.json')),
      'bannedIps' => File(path.join(serverPath, 'banned-ips.json')),
      _ => throw ArgumentError('Unknown storage key: $storageKey'),
    };
  }

  Future<List<String>> readPlayedPlayers(String serverPath) async {
    final Set<String> players = <String>{};
    final Set<String> cachedUuids = <String>{};
    final String userCachePath = await _resolvePathCaseInsensitively(
      serverPath,
      <String>['usercache.json'],
    );
    final File userCacheFile = File(userCachePath);
    try {
      if (await userCacheFile.exists()) {
        final String content = await userCacheFile.readAsString();
        if (content.trim().isNotEmpty) {
          final Object? decoded = jsonDecode(content);
          if (decoded is List<dynamic>) {
            for (final Object? item in decoded) {
              if (item is Map<String, dynamic>) {
                final String? name = item['name'] as String?;
                final String? uuid = item['uuid'] as String?;
                if (name != null && name.trim().isNotEmpty) {
                  players.add(name.trim());
                }
                if (uuid != null && uuid.trim().isNotEmpty) {
                  cachedUuids.add(uuid.replaceAll('-', '').toLowerCase());
                }
              }
            }
          }
        }
      }
    } catch (_) {
      // Fall through to playerdata discovery.
    }

    final String levelName = await _resolveLevelName(serverPath);
    final String playerdataPath = await _resolvePathCaseInsensitively(
      serverPath,
      <String>[levelName, 'playerdata'],
    );
    final Directory playerdataDir = Directory(playerdataPath);
    if (await playerdataDir.exists()) {
      try {
        await for (final FileSystemEntity entity in playerdataDir.list()) {
          if (entity is File && entity.path.toLowerCase().endsWith('.dat')) {
            final String uuid = path.basenameWithoutExtension(entity.path);
            final String normalizedUuid = uuid.replaceAll('-', '').toLowerCase();
            if (uuid.trim().isNotEmpty && !cachedUuids.contains(normalizedUuid)) {
              players.add(uuid.trim());
            }
          }
        }
      } catch (e) {
        debugPrint('Failed to list playerdata folder: $e');
      }
    }

    return players.toList()
      ..sort((String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  Future<List<PlayerRecord>> readPlayerRecords(String serverPath) async {
    final Map<String, PlayerRecord> records = <String, PlayerRecord>{};

    void addRecord(PlayerRecord record) {
      if (!record.hasName && !record.hasUuid) {
        return;
      }
      final String key = record.normalizedKey;
      final PlayerRecord? existing = records[key];
      records[key] = existing == null ? record : existing.merge(record);
    }

    final String userCachePath = await _resolvePathCaseInsensitively(
      serverPath,
      <String>['usercache.json'],
    );
    final File userCacheFile = File(userCachePath);
    if (await userCacheFile.exists()) {
      try {
        final String content = await userCacheFile.readAsString();
        if (content.trim().isNotEmpty) {
          final Object? decoded = jsonDecode(content);
          if (decoded is List<dynamic>) {
            for (final Object? item in decoded) {
              if (item is Map<String, dynamic>) {
                addRecord(PlayerRecord(
                  name: item['name'] as String?,
                  uuid: item['uuid'] as String?,
                  source: 'usercache',
                ));
              }
            }
          }
        }
      } catch (e) {
        debugPrint('Failed to parse usercache.json: $e');
      }
    }

    for (final String fileName in <String>[
      'whitelist.json',
      'ops.json',
      'banned-players.json',
    ]) {
      final String filePath = await _resolvePathCaseInsensitively(
        serverPath,
        <String>[fileName],
      );
      final File file = File(filePath);
      if (!await file.exists()) {
        continue;
      }
      try {
        final String content = await file.readAsString();
        if (content.trim().isEmpty) {
          continue;
        }
        final Object? decoded = jsonDecode(content);
        if (decoded is List<dynamic>) {
          for (final Object? item in decoded) {
            if (item is Map<String, dynamic>) {
              addRecord(PlayerRecord(
                name: item['name'] as String?,
                uuid: item['uuid'] as String?,
                source: fileName,
              ));
            }
          }
        }
      } catch (e) {
        debugPrint('Failed to parse $fileName: $e');
      }
    }

    final String levelName = await _resolveLevelName(serverPath);
    for (final String folderName in <String>['playerdata', 'stats']) {
      final String folderPath = await _resolvePathCaseInsensitively(
        serverPath,
        <String>[levelName, folderName],
      );
      final Directory folder = Directory(folderPath);
      if (!await folder.exists()) {
        continue;
      }
      try {
        await for (final FileSystemEntity entity in folder.list()) {
          if (entity is File &&
              (entity.path.toLowerCase().endsWith('.dat') ||
                  entity.path.toLowerCase().endsWith('.json'))) {
            final String uuid = path.basenameWithoutExtension(entity.path);
            addRecord(PlayerRecord(uuid: uuid, source: folderName));
          }
        }
      } catch (e) {
        debugPrint('Failed to list folder $folderName: $e');
      }
    }

    return records.values.toList()
      ..sort(
        (PlayerRecord a, PlayerRecord b) =>
            a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
      );
  }

  Future<String> _resolvePathCaseInsensitively(
    String basePath,
    List<String> segments,
  ) async {
    var currentPath = basePath;
    for (final String segment in segments) {
      final Directory dir = Directory(currentPath);
      if (!await dir.exists()) {
        currentPath = path.join(currentPath, segment);
        continue;
      }

      var found = false;
      try {
        await for (final FileSystemEntity entity in dir.list()) {
          final String name = path.basename(entity.path);
          if (name.toLowerCase() == segment.toLowerCase()) {
            currentPath = entity.path;
            found = true;
            break;
          }
        }
      } catch (e) {
        debugPrint('Failed to list directory during case-insensitive resolution: $e');
      }

      if (!found) {
        currentPath = path.join(currentPath, segment);
      }
    }
    return currentPath;
  }

  Future<String> _resolveLevelName(String serverPath) async {
    final String propertiesPath = await _resolvePathCaseInsensitively(
      serverPath,
      <String>['server.properties'],
    );
    final File propertiesFile = File(propertiesPath);
    if (await propertiesFile.exists()) {
      try {
        final List<String> lines = await propertiesFile.readAsLines();
        for (final String line in lines) {
          final String trimmed = line.trim();
          if (trimmed.startsWith('level-name=')) {
            final String value = trimmed.split('=').sublist(1).join('=').trim();
            if (value.isNotEmpty) {
              return value;
            }
          }
        }
      } catch (e) {
        debugPrint('Failed to read level-name from server.properties: $e');
      }
    }
    return 'world';
  }
}
