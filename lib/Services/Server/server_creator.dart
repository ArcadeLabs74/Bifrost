import 'package:bifrost/Models/action_result.dart';
import 'package:bifrost/Models/add_server_result.dart';
import 'package:bifrost/Models/server_jar_artifact.dart';
import 'package:bifrost/Models/server_phase.dart';
import 'package:bifrost/Services/server_storage_service.dart';
import 'package:flutter/foundation.dart';

/// Creates a new server: folder, jar download, metadata. Owns the
/// "creating a server" state the home screen shows as a progress card.
///
/// `ServerManagerService.createServer` calls [create] and forwards this
/// notifier's changes to its own listeners, so pages don't need to know
/// about it.
class ServerCreator extends ChangeNotifier {
  ServerCreator({
    required ServerStorageService storage,
    required ServerJarProvider vanillaJarProvider,
    required ServerJarProvider paperJarProvider,
  }) : _storage = storage,
       _vanillaJarProvider = vanillaJarProvider,
       _paperJarProvider = paperJarProvider;

  final ServerStorageService _storage;
  final ServerJarProvider _vanillaJarProvider;
  final ServerJarProvider _paperJarProvider;

  ServerCreationStage _stage = ServerCreationStage.idle;

  /// Which step is running (idle when none).
  ServerCreationStage get stage => _stage;

  bool get isCreating => _stage.isActive;

  /// Name of the server being created, while [isCreating].
  String? serverName;

  /// File being downloaded, once resolved.
  String? fileName;

  int downloadedBytes = 0;
  int? totalBytes;

  bool _cancelled = false;
  DateTime _lastProgressNotify = DateTime(0);

  void _setStage(ServerCreationStage stage) {
    _stage = stage;
    notifyListeners();
  }

  /// Asks the running creation to stop at its next step.
  void cancel() {
    if (isCreating) {
      _cancelled = true;
      notifyListeners();
    }
  }

  /// Creates [newServer]. [onCreated] runs while the progress card is still
  /// showing (the caller reloads its server list there), so the new server
  /// replaces the card without a gap. A partly created folder is deleted on
  /// failure.
  Future<ActionResult> create(
    AddServerResult newServer, {
    required Future<void> Function() onCreated,
  }) async {
    _stage = ServerCreationStage.preparing;
    _cancelled = false;
    serverName = newServer.name;
    fileName = null;
    downloadedBytes = 0;
    totalBytes = null;
    notifyListeners();

    ServerStorageResult? storageResult;
    try {
      _throwIfCancelled();
      storageResult = await _storage.createServerStructure(newServer);
      _throwIfCancelled();
      final ServerJarDownloadResult downloadResult =
          await _downloadJar(newServer, storageResult);
      _throwIfCancelled();

      final ServerJarArtifact artifact = downloadResult.artifact;
      _setStage(ServerCreationStage.finishing);
      await _storage.writeDownloadMetadata(
        storage: storageResult,
        downloadMetadata: <String, Object?>{
          'project': artifact.projectName,
          'minecraftVersion': artifact.minecraftVersion,
          'fileName': artifact.fileName,
          'downloadUrl': artifact.downloadUrl.toString(),
          'sha1': artifact.sha1 ?? artifact.sha256,
          'buildId': artifact.buildId,
          'channel': artifact.channel,
          'path': downloadResult.destinationFile.path,
        },
      );

      await onCreated();
      return ActionSuccess('Created ${newServer.name} and downloaded ${artifact.fileName}');
    } catch (error) {
      if (storageResult != null) {
        try {
          await _storage.deleteServerDirectory(storageResult.serverDirectory.path);
        } catch (cleanupError) {
          debugPrint('Failed to clean up partial server directory: $cleanupError');
        }
      }
      return ActionFailure(switch (error) {
        _ when _cancelled => 'Server creation cancelled.',
        ServerJarDownloadException(:final String message) => message,
        ServerStorageException(:final String message) => message,
        _ => 'Unable to create the selected server: $error',
      });
    } finally {
      _stage = ServerCreationStage.idle;
      serverName = null;
      fileName = null;
      downloadedBytes = 0;
      totalBytes = null;
      notifyListeners();
    }
  }

  void _throwIfCancelled() {
    if (_cancelled) {
      throw const ServerCreateCancelledException();
    }
  }

  ServerJarProvider _providerFor(String serverType) {
    return serverType.toLowerCase() == 'paper'
        ? _paperJarProvider
        : _vanillaJarProvider;
  }

  Future<ServerJarDownloadResult> _downloadJar(
    AddServerResult newServer,
    ServerStorageResult storageResult,
  ) async {
    _throwIfCancelled();
    final ServerJarProvider provider = _providerFor(newServer.serverType);
    _setStage(ServerCreationStage.resolving);
    final ServerJarArtifact artifact = await provider.resolveArtifact(
      newServer.version,
    );
    _throwIfCancelled();
    fileName = artifact.fileName;
    _setStage(ServerCreationStage.downloading);

    return provider.downloadResolvedArtifact(
      artifact: artifact,
      storage: storageResult,
      onProgress: (int receivedBytes, int? total) {
        _throwIfCancelled();
        downloadedBytes = receivedBytes;
        totalBytes = total;
        // Throttle rebuilds to roughly one per frame.
        final DateTime now = DateTime.now();
        if (now.difference(_lastProgressNotify).inMilliseconds > 16) {
          _lastProgressNotify = now;
          notifyListeners();
        }
      },
    );
  }

  void reset() {
    _stage = ServerCreationStage.idle;
    _cancelled = false;
    serverName = null;
    fileName = null;
    downloadedBytes = 0;
    totalBytes = null;
  }
}

class ServerCreateCancelledException implements Exception {
  const ServerCreateCancelledException();
  @override
  String toString() =>
      'ServerCreateCancelledException: The server creation was cancelled by the user.';
}
