import 'dart:io';

import 'package:bifrost/Services/Storage/server_properties_store.dart';
import 'package:bifrost/Services/Storage/storage_files.dart';
import 'package:bifrost/Services/server_storage_service.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

/// A server's world folder: locating it, backing it up, and replacing it
/// safely.
class WorldStore {
  const WorldStore({
    ServerPropertiesStore properties = const ServerPropertiesStore(),
  }) : _properties = properties;

  final ServerPropertiesStore _properties;

  /// The world folder named by `level-name` in server.properties.
  ///
  /// Throws if `level-name` points outside the server folder (for example
  /// `../other`), because callers delete and replace this folder.
  Future<String> resolveWorldDirectoryPath(String serverPath) async {
    final Map<String, String> properties = await _properties.readServerProperties(serverPath);
    final String levelName = properties['level-name']?.trim().isNotEmpty == true
        ? properties['level-name']!.trim()
        : 'world';
    final String serverRoot = path.normalize(serverPath);
    final String worldPath = path.normalize(path.join(serverRoot, levelName));
    if (!path.isWithin(serverRoot, worldPath)) {
      throw ServerStorageException(
        'level-name "$levelName" in server.properties points outside the server folder. '
        'Use a plain folder name such as "world".',
      );
    }
    return worldPath;
  }

  /// Replaces the server's world with new contents, without risking the
  /// current world.
  ///
  /// 1. [fill] writes the new world into an empty staging folder inside the
  ///    server folder.
  /// 2. The staging folder must contain `level.dat`, either at its root or
  ///    inside a single top-level folder (older Bifrost zips and many
  ///    downloaded worlds are wrapped like that).
  /// 3. The current world, if any, is backed up to `backups/`. If the backup
  ///    fails, nothing is changed.
  /// 4. Folders are swapped with renames, so the world folder is never half
  ///    written.
  ///
  /// Returns the backup folder path, or null if there was no world to back up.
  Future<String?> replaceWorld({
    required String serverPath,
    required Future<void> Function(Directory staging) fill,
    String backupLabel = 'replace',
  }) async {
    final String stamp = DateTime.now().millisecondsSinceEpoch.toString();
    final Directory staging = Directory(
      path.join(serverPath, '.bifrost-staging-$stamp'),
    );
    Directory? oldWorld;
    bool swapped = false;
    try {
      final String worldPath = await resolveWorldDirectoryPath(serverPath);
      final Directory worldDirectory = Directory(worldPath);

      await staging.create(recursive: true);
      await fill(staging);

      final Directory? newWorldRoot = await _findWorldRoot(staging);
      if (newWorldRoot == null) {
        throw const ServerStorageException(
          'That does not look like a Minecraft world: no level.dat was found.',
        );
      }

      String? backupPath;
      if (await worldDirectory.exists()) {
        final Directory backupsDirectory = Directory(
          path.join(serverPath, 'backups'),
        );
        await backupsDirectory.create(recursive: true);
        final Directory backup = Directory(
          path.join(backupsDirectory.path, 'world-before-$backupLabel-$stamp'),
        );
        await copyDirectory(worldDirectory, backup);
        backupPath = backup.path;

        oldWorld = await worldDirectory.rename(
          path.join(serverPath, '.bifrost-old-world-$stamp'),
        );
      }

      try {
        await newWorldRoot.rename(worldPath);
        swapped = true;
      } catch (_) {
        // Put the original world back before reporting the failure.
        if (oldWorld != null && !await worldDirectory.exists()) {
          await oldWorld.rename(worldPath);
          oldWorld = null;
        }
        rethrow;
      }

      return backupPath;
    } on ServerStorageException {
      rethrow;
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to replace the world at ${error.path ?? serverPath}: ${error.message}',
      );
    } catch (error) {
      throw ServerStorageException('Unable to replace the world: $error');
    } finally {
      // The previous world is only removed once the new one is in place.
      // If anything failed, it is left on disk (and a backup copy exists).
      for (final Directory? leftover in <Directory?>[
        staging,
        if (swapped) oldWorld,
      ]) {
        if (leftover != null && await leftover.exists()) {
          try {
            await leftover.delete(recursive: true);
          } catch (e) {
            debugPrint('Failed to clean up ${leftover.path}: $e');
          }
        }
      }
    }
  }

  /// [directory] itself if it holds `level.dat`, or its only sub-folder if
  /// that holds `level.dat`; otherwise null.
  Future<Directory?> _findWorldRoot(Directory directory) async {
    if (await File(path.join(directory.path, 'level.dat')).exists()) {
      return directory;
    }
    final List<Directory> folders = <Directory>[];
    await for (final FileSystemEntity entity in directory.list(followLinks: false)) {
      final String name = path.basename(entity.path);
      if (entity is Directory && !name.startsWith('.') && name != '__MACOSX') {
        folders.add(entity);
      }
    }
    if (folders.length == 1 &&
        await File(path.join(folders.single.path, 'level.dat')).exists()) {
      return folders.single;
    }
    return null;
  }

  /// Whether the server's world folder contains a generated world.
  Future<bool> hasGeneratedWorld(String serverPath) async {
    final String worldPath = await resolveWorldDirectoryPath(serverPath);
    return File(path.join(worldPath, 'level.dat')).exists();
  }

  Future<String> exportWorldBackup(String serverPath) async {
    try {
      final String worldPath = await resolveWorldDirectoryPath(serverPath);
      final Directory worldDirectory = Directory(worldPath);
      if (!await worldDirectory.exists()) {
        throw const ServerStorageException('World folder does not exist yet.');
      }

      final Directory backupsDirectory = Directory(path.join(serverPath, 'backups'));
      await backupsDirectory.create(recursive: true);
      final String stamp = DateTime.now().millisecondsSinceEpoch.toString();
      final Directory destination = Directory(
        path.join(backupsDirectory.path, 'world-export-$stamp'),
      );
      await copyDirectory(worldDirectory, destination);
      return destination.path;
    } on ServerStorageException {
      rethrow;
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to export world at ${error.path ?? serverPath}: ${error.message}',
      );
    } catch (error) {
      throw ServerStorageException('Unable to export world: $error');
    }
  }

  /// Replaces the world with a copy of [sourcePath]. Returns the backup
  /// folder of the previous world, or null if there was none.
  Future<String?> importWorldFromDirectory({
    required String serverPath,
    required String sourcePath,
  }) async {
    final Directory sourceDirectory = Directory(sourcePath);
    if (!await sourceDirectory.exists()) {
      throw const ServerStorageException('Selected world folder does not exist.');
    }
    final String worldPath = await resolveWorldDirectoryPath(serverPath);
    final String normalizedSource = path.normalize(sourceDirectory.absolute.path);
    if (path.equals(normalizedSource, worldPath) ||
        path.isWithin(worldPath, normalizedSource)) {
      throw const ServerStorageException(
        'That folder is already this server\'s world.',
      );
    }

    return replaceWorld(
      serverPath: serverPath,
      backupLabel: 'import',
      fill: (Directory staging) => copyDirectory(
        sourceDirectory,
        Directory(path.join(staging.path, 'world')),
      ),
    );
  }

  /// Backs up and removes the world, then sets a new random seed so the
  /// server generates a fresh world on next start.
  Future<({String seed, String? backupPath})> regenerateWorldWithRandomSeed(
    String serverPath,
  ) async {
    try {
      final String seed = DateTime.now().microsecondsSinceEpoch.toString();
      final String worldPath = await resolveWorldDirectoryPath(serverPath);
      final Directory worldDirectory = Directory(worldPath);
      String? backupPath;
      if (await worldDirectory.exists()) {
        final Directory backupsDirectory = Directory(path.join(serverPath, 'backups'));
        await backupsDirectory.create(recursive: true);
        final Directory backup = Directory(
          path.join(backupsDirectory.path, 'world-before-regenerate-$seed'),
        );
        await copyDirectory(worldDirectory, backup);
        backupPath = backup.path;
        await worldDirectory.delete(recursive: true);
      }
      await _properties.updateServerProperty(serverPath: serverPath, key: 'level-seed', value: seed);
      return (seed: seed, backupPath: backupPath);
    } on ServerStorageException {
      rethrow;
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to regenerate world at ${error.path ?? serverPath}: ${error.message}',
      );
    } catch (error) {
      throw ServerStorageException('Unable to regenerate world: $error');
    }
  }
}
