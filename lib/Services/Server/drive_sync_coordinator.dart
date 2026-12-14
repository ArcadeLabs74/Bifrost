import 'dart:async';
import 'dart:io';

import 'package:bifrost/Models/action_result.dart';
import 'package:bifrost/Models/bifrost_server.dart';
import 'package:bifrost/Models/server_phase.dart';
import 'package:bifrost/Services/Server/server_event_notifier.dart';
import 'package:bifrost/Services/Server/server_preferences.dart';
import 'package:bifrost/Services/google_drive_sync_service.dart';
import 'package:bifrost/Services/server_storage_service.dart';
import 'package:bifrost/Utils/error_text.dart';
import 'package:bifrost/Utils/zip_utility.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// What [DriveSyncCoordinator] needs from `ServerManagerService`.
abstract interface class DriveSyncHost {
  /// The current copy of [server] (its phase may have changed).
  BifrostServer latestServer(BifrostServer server);

  Future<String> resolveWorldDirectoryPath(BifrostServer server);

  Future<ActionResult> withWorldOperation(
    BifrostServer server,
    Future<ActionResult> Function() operation,
  );

  Future<void> requireWorldIdle(BifrostServer server);

  Future<void> confirmSaveCommand(BifrostServer server, String command);

  Future<ActionResult> stopServer(BifrostServer server);

  /// Completes once the native runtime reports no server running; throws
  /// if that doesn't happen in time.
  Future<void> waitForServerIdle();

  void recordSyncTime(String serverPath, DateTime when);

  void logActivity(String serverPath, String message, {bool isError});
}

/// Uploads a server's world to Google Drive and restores it from there.
/// Owns [activity], so only one sync runs at a time.
///
/// `ServerManagerService` exposes it as `driveSync` and forwards its
/// changes, so pages keep using `serverManager.isSyncing`.
class DriveSyncCoordinator extends ChangeNotifier {
  DriveSyncCoordinator({
    required DriveSyncHost host,
    required ServerStorageService storage,
    required ServerPreferences preferences,
    required ServerEventNotifier events,
    required GoogleDriveSyncService Function() drive,
  }) : _host = host,
       _storage = storage,
       _preferences = preferences,
       _events = events,
       _driveProvider = drive;

  final DriveSyncHost _host;
  final ServerStorageService _storage;
  final ServerPreferences _preferences;
  final ServerEventNotifier _events;

  /// Resolved lazily so tests never touch Google Sign-In unless they inject it.
  final GoogleDriveSyncService Function() _driveProvider;
  GoogleDriveSyncService get _drive => _driveProvider();

  SyncActivity _activity = SyncActivity.idle;

  /// What Google Drive sync is doing right now.
  SyncActivity get activity => _activity;

  bool get isSyncing => _activity.isActive;

  /// Whether a Google account is signed in (auto-sync needs one).
  bool get isSignedIn => _drive.currentUser != null;

  void _setActivity(SyncActivity activity) {
    _activity = activity;
    notifyListeners();
  }

  // ---------------------------------------------------------------- upload

  Future<ActionResult> upload(BifrostServer server) =>
      _host.withWorldOperation(server, () => _upload(server));

  Future<ActionResult> _upload(BifrostServer server) async {
    if (isSyncing) {
      return const ActionFailure('Sync already in progress.');
    }
    server = _host.latestServer(server);
    // While starting or stopping the world is being written without a
    // save-off guard, so a zip taken now could be inconsistent.
    if (server.phase.isTransitioning) {
      return const ActionFailure(
        'Wait until the server has finished starting or stopping, then sync again.',
      );
    }
    _setActivity(SyncActivity.uploading);

    File? zipFile;

    try {
      final String worldPath = await _host.resolveWorldDirectoryPath(server);
      // The empty world folder made at creation has no level.dat; uploading
      // it would replace a real backup with nothing.
      if (!await _storage.hasGeneratedWorld(server.path)) {
        throw Exception(
          'No world has been generated yet. Start the server once to create the world before syncing to Google Drive.',
        );
      }

      final Directory cacheDir = await getTemporaryDirectory();
      zipFile = File(
        '${cacheDir.path}/${GoogleDriveSyncService.syncZipNameFor(server.name)}',
      );

      if (server.isOnline) {
        await withSavingPaused(
          (command) => _host.confirmSaveCommand(server, command),
          () => ZipUtility.zipDirectory(Directory(worldPath), zipFile!),
        );
      } else {
        await _host.requireWorldIdle(server);
        await ZipUtility.zipDirectory(Directory(worldPath), zipFile);
      }

      final String fileId = await _drive.uploadWorldSyncFile(
        serverName: server.name,
        zipFile: zipFile,
        localWorldPath: worldPath,
        version: server.version,
        type: server.type,
        memoryLabel: server.memoryLabel,
        existingFileId: await _preferences.loadDriveFileId(server.path),
      );

      final DateTime now = DateTime.now();
      _host.recordSyncTime(server.path, now);
      await _preferences.recordUpload(
        serverPath: server.path,
        fileId: fileId,
        syncedAt: now,
        currentUserEmail: _drive.currentUser?.email,
      );

      return _finish(
        server,
        ActionSuccess('Successfully backed up world to Google Drive! File ID: $fileId'),
      );
    } catch (e) {
      return _finish(
        server,
        ActionFailure('Failed to sync to Google Drive: ${describeError(e)}'),
      );
    } finally {
      _deleteQuietly(zipFile);
      _setActivity(SyncActivity.idle);
    }
  }

  // -------------------------------------------------------------- download

  /// Replaces [server]'s world with the Drive file [fileId], stopping the
  /// server first if needed. The current world is backed up and only
  /// replaced once the download is known to be a valid world.
  Future<ActionResult> download(BifrostServer server, String fileId) =>
      _host.withWorldOperation(server, () => _download(server, fileId));

  Future<ActionResult> _download(BifrostServer server, String fileId) async {
    if (isSyncing) {
      return const ActionFailure('Sync already in progress.');
    }
    server = _host.latestServer(server);
    _setActivity(SyncActivity.downloading);

    File? zipFile;
    try {
      if (server.isOnline || server.isBusy) {
        final stopped = await _host.stopServer(server);
        if (stopped.isFailure) return _finish(server, stopped);
        try {
          await _host.waitForServerIdle();
        } catch (_) {
          throw Exception(
            'Could not stop server automatically. Please stop the server manually before syncing.',
          );
        }
      }

      await _host.requireWorldIdle(server);
      final Directory cacheDir = await getTemporaryDirectory();
      final File downloaded = File(
        '${cacheDir.path}/download_${GoogleDriveSyncService.syncZipNameFor(server.name)}',
      );
      zipFile = downloaded;

      await _drive.downloadWorldSyncFile(fileId: fileId, destinationFile: downloaded);

      // Unzips into a staging folder, checks it really is a world, backs up
      // the current world and only then swaps them. A corrupt or partial
      // download leaves the current world untouched.
      await _host.requireWorldIdle(server);
      final String? backup = await _storage.replaceWorld(
        serverPath: server.path,
        backupLabel: 'drive-restore',
        fill: (Directory staging) => ZipUtility.unzipFile(downloaded, staging),
      );

      final String? ownerEmail = await _drive.getFileOwnerEmail(fileId);
      final String? currentUserEmail = _drive.currentUser?.email;
      final bool isReceived = ownerEmail != null &&
          currentUserEmail != null &&
          ownerEmail.toLowerCase() != currentUserEmail.toLowerCase();

      final DateTime now = DateTime.now();
      _host.recordSyncTime(server.path, now);
      await _preferences.recordDownload(
        serverPath: server.path,
        fileId: fileId,
        syncedAt: now,
        isReceived: isReceived,
        ownerEmail: ownerEmail,
      );

      return _finish(
        server,
        ActionSuccess(
          'Successfully downloaded and synced world from Google Drive!${backupNote(backup)}',
        ),
      );
    } catch (e) {
      return _finish(
        server,
        ActionFailure('Failed to download and sync: ${describeError(e)}'),
      );
    } finally {
      _deleteQuietly(zipFile);
      _setActivity(SyncActivity.idle);
    }
  }

  // --------------------------------------------------------------- helpers

  /// Even if the acknowledgement is lost, save-off may have taken effect.
  @visibleForTesting
  static Future<void> withSavingPaused(
    Future<void> Function(String) command,
    Future<void> Function() snapshot,
  ) async {
    try {
      await command('save-off');
      await command('save-all flush');
      await snapshot();
    } finally {
      try {
        await command('save-on');
      } catch (error) {
        throw Exception('Autosave could not be confirmed. Run save-on in the '
            'server console immediately. ${describeError(error)}');
      }
    }
  }

  /// Logs [result] and sends the Discord sync notification.
  ActionResult _finish(BifrostServer server, ActionResult result) {
    final bool failed = result is ActionFailure;
    _host.logActivity(server.path, result.message, isError: failed);
    unawaited(
      _events.onWorldSynced(server, result.message).then((String? error) {
        if (error != null && error.isNotEmpty) {
          _host.logActivity(server.path, error, isError: true);
        }
      }),
    );
    return result;
  }

  /// ` Previous world saved in backups/<folder>.` or empty if no backup.
  static String backupNote(String? backupPath) {
    if (backupPath == null || backupPath.isEmpty) {
      return '';
    }
    final String folder = backupPath.split(RegExp(r'[\\/]')).last;
    return ' Previous world saved in backups/$folder.';
  }

  static void _deleteQuietly(File? file) {
    if (file == null || !file.existsSync()) {
      return;
    }
    try {
      file.deleteSync();
    } catch (e) {
      debugPrint('Failed to delete temporary sync zip file: $e');
    }
  }
}
