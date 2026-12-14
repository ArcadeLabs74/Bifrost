import 'dart:convert';
import 'dart:io';

import 'package:bifrost/Models/add_server_result.dart';
import 'package:bifrost/Models/player_record.dart';
import 'package:bifrost/Services/Server/server_keys.dart';
import 'package:bifrost/Services/Storage/player_list_store.dart';
import 'package:bifrost/Services/Storage/server_properties_store.dart';
import 'package:bifrost/Services/Storage/storage_files.dart';
import 'package:bifrost/Services/Storage/world_store.dart';
import 'package:bifrost/Services/storage_access_service.dart';
import 'package:bifrost/Utils/settings_repository.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

class ServerStorageException implements Exception {
  const ServerStorageException(this.message);

  final String message;

  @override
  String toString() => 'ServerStorageException: $message';
}

class ServerStorageResult {
  const ServerStorageResult({
    required this.serverDirectory,
    required this.worldDirectory,
    required this.jarsDirectory,
    required this.modsDirectory,
    required this.backupsDirectory,
    required this.propertiesFile,
    required this.metadataFile,
  });

  final Directory serverDirectory;
  final Directory worldDirectory;
  final Directory jarsDirectory;
  final Directory modsDirectory;
  final Directory backupsDirectory;
  final File propertiesFile;
  final File metadataFile;
}

class ServerLaunchConfig {
  const ServerLaunchConfig({
    required this.serverDirectory,
    required this.jarFilePath,
    required this.maxRamMb,
    required this.metadataFile,
  });

  final Directory serverDirectory;
  final String jarFilePath;
  final int maxRamMb;
  final File metadataFile;
}

class ServerStorageService {
  const ServerStorageService({
    SettingsRepository settingsRepository = const SettingsRepository(),
    StorageAccessService storageAccessService = const StorageAccessService(),
    ServerPropertiesStore properties = const ServerPropertiesStore(),
    WorldStore worlds = const WorldStore(),
    PlayerListStore players = const PlayerListStore(),
  }) : _settingsRepository = settingsRepository,
       _storageAccessService = storageAccessService,
       _properties = properties,
       _worlds = worlds,
       _players = players;

  final SettingsRepository _settingsRepository;
  final StorageAccessService _storageAccessService;
  final ServerPropertiesStore _properties;
  final WorldStore _worlds;
  final PlayerListStore _players;

  // ------------------------------------------------ delegated: properties

  Future<Map<String, String>> readServerProperties(String serverPath) =>
      _properties.readServerProperties(serverPath);

  Future<void> updateServerProperty({
    required String serverPath,
    required String key,
    required String value,
  }) =>
      _properties.updateServerProperty(serverPath: serverPath, key: key, value: value);

  Future<bool> isEulaAccepted(String serverPath) => _properties.isEulaAccepted(serverPath);

  Future<void> acceptEula(String serverPath) => _properties.acceptEula(serverPath);

  // ---------------------------------------------------- delegated: worlds

  /// See [WorldStore.resolveWorldDirectoryPath].
  Future<String> resolveWorldDirectoryPath(String serverPath) =>
      _worlds.resolveWorldDirectoryPath(serverPath);

  /// See [WorldStore.replaceWorld].
  Future<String?> replaceWorld({
    required String serverPath,
    required Future<void> Function(Directory staging) fill,
    String backupLabel = 'replace',
    String? regenerationSeed,
  }) => _worlds.replaceWorld(
    serverPath: serverPath,
    fill: fill,
    backupLabel: backupLabel,
    regenerationSeed: regenerationSeed,
  );

  Future<bool> hasGeneratedWorld(String serverPath) => _worlds.hasGeneratedWorld(serverPath);

  Future<String> exportWorldBackup(String serverPath) => _worlds.exportWorldBackup(serverPath);

  Future<String?> importWorldFromDirectory({
    required String serverPath,
    required String sourcePath,
  }) =>
      _worlds.importWorldFromDirectory(serverPath: serverPath, sourcePath: sourcePath);

  Future<({String seed, String? backupPath})> regenerateWorldWithRandomSeed(
    String serverPath,
  ) async {
    final seed = DateTime.now().microsecondsSinceEpoch.toString();
    final backup = await replaceWorld(
      serverPath: serverPath,
      backupLabel: 'regenerate',
      regenerationSeed: seed,
      fill: (_) async {},
    );
    return (seed: seed, backupPath: backup);
  }

  // --------------------------------------------------- delegated: players

  Future<Map<String, List<String>>> readPlayerAccessLists(String serverPath) =>
      _players.readPlayerAccessLists(serverPath);

  Future<void> addPlayerAccessEntryOffline({
    required String serverPath,
    required String storageKey,
    required String value,
    String? uuid,
  }) =>
      _players.addPlayerAccessEntryOffline(
        serverPath: serverPath,
        storageKey: storageKey,
        value: value,
        uuid: uuid,
      );

  Future<void> removePlayerAccessEntryOffline({
    required String serverPath,
    required String storageKey,
    required String value,
  }) =>
      _players.removePlayerAccessEntryOffline(
        serverPath: serverPath,
        storageKey: storageKey,
        value: value,
      );

  Future<List<String>> readPlayedPlayers(String serverPath) =>
      _players.readPlayedPlayers(serverPath);

  Future<List<PlayerRecord>> readPlayerRecords(String serverPath) =>
      _players.readPlayerRecords(serverPath);

  // ------------------------------------------------------- server folders

  /// Returns `true` when the app has full filesystem access.
  Future<bool> hasAllFilesAccess() {
    return _storageAccessService.hasAllFilesAccess();
  }

  /// Opens the system settings page for the user to grant
  /// MANAGE_EXTERNAL_STORAGE.
  Future<void> requestAllFilesAccess() {
    return _storageAccessService.requestAllFilesAccess();
  }

  Future<ServerStorageResult> createServerStructure(
    AddServerResult server,
  ) async {
    try {
      final String baseDirectoryPath = await resolveBaseDirectoryPath();
      final Directory baseDirectory = Directory(baseDirectoryPath);
      await baseDirectory.create(recursive: true);
      await _validateWritableBaseDirectory(baseDirectory);

      final Directory serverDirectory = await _createUniqueServerDirectory(
        baseDirectory,
        server.name,
      );

      final Directory worldDirectory = Directory(
        path.join(serverDirectory.path, 'world'),
      );
      final Directory jarsDirectory = Directory(
        path.join(serverDirectory.path, 'jars'),
      );
      final Directory modsDirectory = Directory(
        path.join(serverDirectory.path, 'mods'),
      );
      final Directory backupsDirectory = Directory(
        path.join(serverDirectory.path, 'backups'),
      );

      await worldDirectory.create(recursive: true);
      await jarsDirectory.create(recursive: true);
      await modsDirectory.create(recursive: true);
      await backupsDirectory.create(recursive: true);

      final File propertiesFile = File(
        path.join(serverDirectory.path, 'server.properties'),
      );
      final File metadataFile = File(
        path.join(serverDirectory.path, 'bifrost_server.json'),
      );

      await propertiesFile.writeAsString(_buildServerProperties(server));
      await metadataFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(<String, Object?>{
          'id': ServerKeys.newId(),
          'name': server.name,
          'version': server.version,
          'type': server.serverType,
          'allocatedRam': server.memoryLabel,
          'download': null,
          'paths': <String, String>{
            'root': serverDirectory.path,
            'world': worldDirectory.path,
            'jars': jarsDirectory.path,
            'mods': modsDirectory.path,
            'backups': backupsDirectory.path,
            'properties': propertiesFile.path,
          },
        }),
      );

      return ServerStorageResult(
        serverDirectory: serverDirectory,
        worldDirectory: worldDirectory,
        jarsDirectory: jarsDirectory,
        modsDirectory: modsDirectory,
        backupsDirectory: backupsDirectory,
        propertiesFile: propertiesFile,
        metadataFile: metadataFile,
      );
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to write server files at ${error.path ?? 'the selected directory'}: ${error.message}',
      );
    } catch (error) {
      throw ServerStorageException('Unable to create server storage: $error');
    }
  }

  Future<List<Map<String, Object>>> loadStoredServers() async {
    try {
      final Directory baseDirectory = Directory(await resolveBaseDirectoryPath());
      if (!await baseDirectory.exists()) {
        return <Map<String, Object>>[];
      }

      final List<Map<String, Object>> servers = <Map<String, Object>>[];
      final Set<String> seenIds = <String>{};
      await for (final FileSystemEntity entity in baseDirectory.list()) {
        if (entity is! Directory) {
          continue;
        }

        final File metadataFile = File(
          path.join(entity.path, 'bifrost_server.json'),
        );
        if (!await metadataFile.exists()) {
          continue;
        }

        try {
          final Map<String, dynamic> metadata =
              jsonDecode(await metadataFile.readAsString()) as Map<String, dynamic>;
          final Map<String, dynamic>? paths = metadata['paths'] as Map<String, dynamic>?;

          // Give servers from older versions (or copied folders that share
          // an id) their own stable id, used to key their saved settings.
          String? id = metadata['id'] as String?;
          if (id == null || id.trim().isEmpty || seenIds.contains(id)) {
            id = ServerKeys.newId();
            metadata['id'] = id;
            await metadataFile.writeAsString(
              const JsonEncoder.withIndent('  ').convert(metadata),
            );
          }
          seenIds.add(id);

          servers.add(<String, Object>{
            'id': id,
            'name': (metadata['name'] as String?)?.trim().isNotEmpty == true
                ? metadata['name'] as String
                : path.basename(entity.path),
            'version': (metadata['version'] as String?) ?? 'Unknown',
            'type': (metadata['type'] as String?) ?? 'Unknown',
            'status': 'Offline',
            'memory': (metadata['allocatedRam'] as String?) ?? '2.0 GB',
            'isOnline': false,
            'path': (paths?['root'] as String?) ?? entity.path,
          });
        } catch (_) {
          continue;
        }
      }

      servers.sort((Map<String, Object> a, Map<String, Object> b) {
        return (a['name'] as String).toLowerCase().compareTo(
          (b['name'] as String).toLowerCase(),
        );
      });
      return servers;
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to read stored servers at ${error.path ?? 'the server directory'}: ${error.message}',
      );
    } catch (error) {
      throw ServerStorageException('Unable to load stored servers: $error');
    }
  }

  /// Server folders (those with a `bifrost_server.json`) directly inside
  /// [baseDirectoryPath]. Empty if the folder doesn't exist.
  Future<List<String>> listServerFolders(String baseDirectoryPath) async {
    final Directory base = Directory(baseDirectoryPath);
    if (!await base.exists()) {
      return <String>[];
    }
    final List<String> folders = <String>[];
    try {
      await for (final FileSystemEntity entity in base.list(followLinks: false)) {
        if (entity is Directory &&
            await File(path.join(entity.path, 'bifrost_server.json')).exists()) {
          folders.add(entity.path);
        }
      }
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to read ${error.path ?? baseDirectoryPath}: ${error.message}',
      );
    }
    folders.sort();
    return folders;
  }

  /// Moves a server folder into [newBaseDirectoryPath] and returns its new
  /// path. Renames when possible, otherwise copies and then deletes the
  /// original. Absolute paths stored in `bifrost_server.json` (including the
  /// jar path used to launch) are rewritten to the new location.
  Future<String> moveServerFolder({
    required String serverPath,
    required String newBaseDirectoryPath,
  }) async {
    final Directory source = Directory(serverPath);
    if (!await source.exists()) {
      throw ServerStorageException('Server folder not found at $serverPath.');
    }
    try {
      final Directory base = Directory(newBaseDirectoryPath);
      await base.create(recursive: true);
      await _validateWritableBaseDirectory(base);

      final String name = path.basename(serverPath);
      String targetPath = path.join(base.path, name);
      var suffix = 2;
      while (await Directory(targetPath).exists() || await File(targetPath).exists()) {
        targetPath = path.join(base.path, '$name-$suffix');
        suffix++;
      }

      try {
        await source.rename(targetPath);
      } on FileSystemException {
        // Different storage volume: rename isn't possible, so copy, then
        // remove the original only after the copy completed.
        await copyDirectory(source, Directory(targetPath));
        await source.delete(recursive: true);
      }

      await _rewriteMetadataPaths(
        File(path.join(targetPath, 'bifrost_server.json')),
        from: serverPath,
        to: targetPath,
      );
      return targetPath;
    } on ServerStorageException {
      rethrow;
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to move ${path.basename(serverPath)}: ${error.message}',
      );
    }
  }

  /// Replaces the [from] prefix with [to] in every path stored in a server's
  /// metadata file.
  Future<void> _rewriteMetadataPaths(
    File metadataFile, {
    required String from,
    required String to,
  }) async {
    if (!await metadataFile.exists()) {
      return;
    }
    final Object? decoded = jsonDecode(await metadataFile.readAsString());
    Object? rewrite(Object? value) {
      if (value is String && path.equals(value, from)) {
        return to;
      }
      if (value is String && path.isWithin(from, value)) {
        return path.join(to, path.relative(value, from: from));
      }
      if (value is Map<String, dynamic>) {
        return value.map((String key, dynamic v) => MapEntry<String, dynamic>(key, rewrite(v)));
      }
      if (value is List<dynamic>) {
        return value.map(rewrite).toList();
      }
      return value;
    }

    await metadataFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(rewrite(decoded)),
    );
  }

  Future<String> resolveBaseDirectoryPath() async {
    final ServerDirectorySettings settings =
        await _settingsRepository.loadServerDirectorySettings();
    if (!settings.useDefaultDirectory) {
      final String customDirectoryPath = settings.customDirectoryPath.trim();
      if (customDirectoryPath.isNotEmpty &&
          path.isAbsolute(customDirectoryPath)) {
        return customDirectoryPath;
      }
    }

    return _resolveDefaultBaseDirectoryPath();
  }

  Future<void> writeDownloadMetadata({
    required ServerStorageResult storage,
    required Map<String, Object?> downloadMetadata,
  }) async {
    try {
      final Map<String, dynamic> currentMetadata =
          jsonDecode(await storage.metadataFile.readAsString())
              as Map<String, dynamic>;

      currentMetadata['download'] = downloadMetadata;

      await storage.metadataFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(currentMetadata),
      );
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to update server metadata at ${error.path ?? storage.metadataFile.path}: ${error.message}',
      );
    } catch (error) {
      throw ServerStorageException('Unable to update server metadata: $error');
    }
  }

  Future<void> deleteServerDirectory(String serverPath) async {
    try {
      Directory serverDirectory = Directory(serverPath);
      if (!await serverDirectory.exists()) {
        final File metadataFile = File(
          path.join(serverPath, 'bifrost_server.json'),
        );
        if (await metadataFile.exists()) {
          final Map<String, dynamic> metadata =
              jsonDecode(await metadataFile.readAsString())
                  as Map<String, dynamic>;
          final Map<String, dynamic>? paths =
              metadata['paths'] as Map<String, dynamic>?;
          final String? rootPath = paths?['root'] as String?;
          if (rootPath != null && rootPath.trim().isNotEmpty) {
            serverDirectory = Directory(rootPath);
          }
        }
      }

      if (!await serverDirectory.exists()) {
        return;
      }

      await serverDirectory.delete(recursive: true);
      if (await serverDirectory.exists()) {
        throw ServerStorageException(
          'Server files still exist at ${serverDirectory.path} after deletion.',
        );
      }
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to delete server files at ${error.path ?? serverPath}: ${error.message}',
      );
    } catch (error) {
      throw ServerStorageException('Unable to delete server storage: $error');
    }
  }

  Future<ServerLaunchConfig> prepareServerLaunch({
    required String serverPath,
    required String memoryLabel,
  }) async {
    try {
      final Directory serverDirectory = Directory(serverPath);
      if (!await serverDirectory.exists()) {
        throw ServerStorageException(
          'Server directory does not exist at $serverPath.',
        );
      }

      final File metadataFile = File(
        path.join(serverDirectory.path, 'bifrost_server.json'),
      );
      if (!await metadataFile.exists()) {
        throw const ServerStorageException(
          'Server metadata file is missing.',
        );
      }

      final Map<String, dynamic> metadata =
          jsonDecode(await metadataFile.readAsString()) as Map<String, dynamic>;
      final Map<String, dynamic>? download =
          metadata['download'] as Map<String, dynamic>?;
      final String? jarFilePath = download?['path'] as String?;

      if (jarFilePath == null || jarFilePath.trim().isEmpty) {
        throw const ServerStorageException(
          'No downloaded server jar is registered for this server yet.',
        );
      }

      final File jarFile = File(jarFilePath);
      if (!await jarFile.exists()) {
        throw ServerStorageException(
          'Server jar not found at $jarFilePath.',
        );
      }

      await _repairLaunchDirectoryForServer(
        serverDirectory: serverDirectory,
        metadataFile: metadataFile,
      );

      return ServerLaunchConfig(
        serverDirectory: serverDirectory,
        jarFilePath: jarFile.path,
        maxRamMb: _parseMemoryLabelToMb(memoryLabel),
        metadataFile: metadataFile,
      );
    } catch (error) {
      if (error is ServerStorageException) rethrow;
      throw ServerStorageException('Unable to prepare the server launch: $error');
    }
  }

  Future<void> _repairLaunchDirectoryForServer({
    required Directory serverDirectory,
    required File metadataFile,
  }) async {
    if (!await metadataFile.exists()) {
      return;
    }

    final Map<String, dynamic> metadata =
        jsonDecode(await metadataFile.readAsString()) as Map<String, dynamic>;
    if (!_isPaperServerMetadata(metadata)) {
      return;
    }

    await _repairPaperExtractionCache(serverDirectory);
  }

  bool _isPaperServerMetadata(Map<String, dynamic> metadata) {
    final String type = (metadata['type'] as String? ?? '').toLowerCase();
    final Map<String, dynamic>? download =
        metadata['download'] as Map<String, dynamic>?;
    final String project = (download?['project'] as String? ?? '').toLowerCase();
    return type == 'paper' || project == 'paper';
  }

  Future<void> _repairPaperExtractionCache(Directory serverDirectory) async {
    final Directory librariesDirectory = Directory(
      path.join(serverDirectory.path, 'libraries'),
    );
    if (!await librariesDirectory.exists()) {
      return;
    }

    final bool hasPaperPathConflict =
        await _hasPaperLibraryPathConflict(librariesDirectory);
    if (!hasPaperPathConflict) {
      return;
    }

    await librariesDirectory.delete(recursive: true);
  }

  Future<bool> _hasPaperLibraryPathConflict(Directory librariesDirectory) async {
    await for (final FileSystemEntity groupEntity
        in librariesDirectory.list(followLinks: false)) {
      if (groupEntity is! Directory) {
        return true;
      }

      await for (final FileSystemEntity artifactEntity
          in groupEntity.list(followLinks: false)) {
        if (artifactEntity is File) {
          return true;
        }
      }
    }

    return false;
  }

  Future<String> _resolveDefaultBaseDirectoryPath() async {
    if (Platform.isAndroid) {
      // With MANAGE_EXTERNAL_STORAGE, use a well-known public path
      // that survives app uninstalls and is browsable in file managers.
      try {
        final String basePath = await _storageAccessService
            .getDefaultExternalBasePath();
        if (basePath.isNotEmpty) {
          return basePath;
        }
      } catch (_) {
        // Fall through to app-internal storage.
      }

      final Directory? externalDirectory = await getExternalStorageDirectory();
      if (externalDirectory != null) {
        return path.join(externalDirectory.path, 'Bifrost');
      }
    }

    final Directory appDirectory = await getApplicationSupportDirectory();
    return path.join(appDirectory.path, 'Bifrost');
  }

  Future<void> _validateWritableBaseDirectory(Directory baseDirectory) async {
    final File probeFile = File(
      path.join(baseDirectory.path, '.bifrost_write_probe'),
    );

    try {
      await probeFile.writeAsString('ok', flush: true);
      if (await probeFile.exists()) {
        await probeFile.delete();
      }
    } on FileSystemException {
      throw ServerStorageException(
        'Bifrost cannot write to ${baseDirectory.path}. Grant "All files access" in Settings or use a different path.',
      );
    }
  }

  Future<Directory> _createUniqueServerDirectory(
    Directory baseDirectory,
    String serverName,
  ) async {
    final String sanitizedName = _slugify(serverName);
    var candidatePath = path.join(baseDirectory.path, sanitizedName);
    var suffix = 2;

    while (await Directory(candidatePath).exists()) {
      candidatePath = path.join(baseDirectory.path, '$sanitizedName-$suffix');
      suffix++;
    }

    final Directory directory = Directory(candidatePath);
    await directory.create(recursive: true);
    return directory;
  }

  String _slugify(String input) {
    final String lower = input.trim().toLowerCase();
    final String hyphenated = lower.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    final String cleaned = hyphenated.replaceAll(RegExp(r'^-+|-+$'), '');
    return cleaned.isEmpty ? 'server' : cleaned;
  }

  String _buildServerProperties(AddServerResult server) {
    return <String>[
      '# Bifrost generated server.properties',
      'motd=${server.name}',
      'level-name=world',
      'level-seed=',
      'hardcore=false',
      'online-mode=true',
      'white-list=false',
      'allow-flight=false',
      'force-gamemode=false',
      'resource-pack=',
      'require-resource-pack=false',
      'max-players=20',
      'enable-command-block=false',
      'spawn-protection=16',
      'difficulty=easy',
      'gamemode=survival',
      'pvp=true',
      'view-distance=10',
      'simulation-distance=10',
    ].join('\n');
  }

  int _parseMemoryLabelToMb(String memoryLabel) {
    final RegExpMatch? match = RegExp(
      r'([0-9]+(?:\.[0-9]+)?)\s*(GB|MB)',
      caseSensitive: false,
    ).firstMatch(memoryLabel.trim());

    if (match == null) {
      return 2048;
    }

    final double value = double.tryParse(match.group(1) ?? '') ?? 2.0;
    final String unit = (match.group(2) ?? 'GB').toUpperCase();

    final int mb = unit == 'GB' ? (value * 1024).round() : value.round();
    return mb < 512 ? 512 : mb;
  }

}

