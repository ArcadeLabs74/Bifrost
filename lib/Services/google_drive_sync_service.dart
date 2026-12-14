import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';

import 'package:bifrost/Models/google_drive_user.dart';

export 'package:bifrost/Models/google_drive_user.dart';

class GoogleDriveSyncService {
  static const bool isAvailable = true;

  GoogleDriveSyncService._internal();
  
  static final GoogleDriveSyncService instance = GoogleDriveSyncService._internal();

  static String syncZipNameFor(String serverName) {
    final String sanitized = serverName.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
    return 'bifrost_sync_$sanitized.zip';
  }

  static String serverNameFromSyncZip(String filename) {
    return filename
        .replaceAll('bifrost_sync_', '')
        .replaceAll('.zip', '')
        .replaceAll('_', ' ');
  }

  /// The OAuth "web" client from google-services.json. google_sign_in 7 uses
  /// Android Credential Manager, which needs it as the server client ID.
  static const String _serverClientId =
      '653767607012-u2rcpp3mjclicjfnkb5h5jt9l1palksn.apps.googleusercontent.com';

  static const List<String> _scopes = <String>[
    drive.DriveApi.driveFileScope,
    drive.DriveApi.driveReadonlyScope,
  ];

  GoogleSignIn get _googleSignIn => GoogleSignIn.instance;

  /// google_sign_in 7 must be initialised exactly once before any other call.
  Future<void>? _initialization;

  Future<void> _ensureInitialized() {
    return _initialization ??= _googleSignIn
        .initialize(serverClientId: _serverClientId)
        .then((_) {
      _googleSignIn.authenticationEvents.listen(
        (GoogleSignInAuthenticationEvent event) {
          _setAccount(switch (event) {
            GoogleSignInAuthenticationEventSignIn() => event.user,
            GoogleSignInAuthenticationEventSignOut() => null,
          });
        },
        onError: (Object _) {},
      );
    });
  }

  /// google_sign_in 7 no longer tracks the current user, so we do.
  GoogleSignInAccount? _account;
  final StreamController<GoogleDriveUser?> _userChanges =
      StreamController<GoogleDriveUser?>.broadcast();

  void _setAccount(GoogleSignInAccount? account) {
    if (account?.id == _account?.id) {
      _account = account;
      return;
    }
    _account = account;
    _userChanges.add(_toUser(account));
  }

  static GoogleDriveUser? _toUser(GoogleSignInAccount? user) {
    if (user == null) return null;
    return GoogleDriveUser(
      email: user.email,
      displayName: user.displayName,
      photoUrl: user.photoUrl,
    );
  }

  GoogleDriveUser? get currentUser => _toUser(_account);

  Stream<GoogleDriveUser?> get onCurrentUserChanged => _userChanges.stream;

  /// Interactive sign-in. Returns null if the user cancels.
  Future<GoogleDriveUser?> signIn() async {
    await _ensureInitialized();
    try {
      final GoogleSignInAccount user =
          await _googleSignIn.authenticate(scopeHint: _scopes);
      _setAccount(user);
      return _toUser(user);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return null;
      }
      rethrow;
    }
  }

  Future<GoogleDriveUser?> signInSilently() async {
    try {
      await _ensureInitialized();
      final GoogleSignInAccount? user =
          await _googleSignIn.attemptLightweightAuthentication();
      if (user != null) {
        _setAccount(user);
      }
      return _toUser(user ?? _account);
    } catch (_) {
      return _toUser(_account);
    }
  }

  Future<void> signOut() async {
    await _ensureInitialized();
    await _googleSignIn.signOut();
    _setAccount(null);
  }

  /// A Drive client for the signed-in user, or null if there is no user or
  /// the Drive scopes can't be granted.
  Future<drive.DriveApi?> _getDriveApi() async {
    await _ensureInitialized();
    final GoogleSignInAccount? user = _account;
    if (user == null) {
      return null;
    }
    final GoogleSignInAuthorizationClient authorization =
        user.authorizationClient;
    final GoogleSignInClientAuthorization granted =
        await authorization.authorizationForScopes(_scopes) ??
            await authorization.authorizeScopes(_scopes);
    return drive.DriveApi(granted.authClient(scopes: _scopes));
  }

  /// Checks if the app has write access (drive.file scope) and requests it if not.
  Future<bool> ensureWriteAccess() async {
    await _ensureInitialized();
    final GoogleSignInAccount? user = _account;
    if (user == null) return false;

    const List<String> writeScope = <String>[drive.DriveApi.driveFileScope];
    try {
      final GoogleSignInClientAuthorization? existing =
          await user.authorizationClient.authorizationForScopes(writeScope);
      if (existing != null) {
        return true;
      }
      await user.authorizationClient.authorizeScopes(writeScope);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Uploads or updates the world zip file on Google Drive.
  /// Returns the Google Drive file ID.
  Future<String> uploadWorldSyncFile({
    required String serverName,
    required File zipFile,
    required String localWorldPath,
    required String version,
    required String type,
    required String memoryLabel,
    String? existingFileId,
  }) async {
    final hasWriteAccess = await ensureWriteAccess();
    if (!hasWriteAccess) {
      throw Exception('Write permission to Google Drive was not granted. Please allow the app to create/update files when prompted.');
    }

    final driveApi = await _getDriveApi();
    if (driveApi == null) {
      throw Exception('User is not authenticated with Google.');
    }

    final filename = syncZipNameFor(serverName);

    // A fresh stream per attempt: a failed upload consumes the previous one.
    drive.Media freshMedia() => drive.Media(
          zipFile.openRead(),
          zipFile.lengthSync(),
        );

    final metadataJson = jsonEncode({
      'version': version,
      'type': type,
      'memoryLabel': memoryLabel,
      'serverName': serverName,
    });
    final descriptionText = 'Bifrost Minecraft World Sync Backup. Path: $localWorldPath. Synced at: ${DateTime.now().toIso8601String()}\nBifrostMetadata:$metadataJson';

    Future<String> update(String id) async {
      final result = await driveApi.files.update(
        drive.File()..description = descriptionText,
        id,
        uploadMedia: freshMedia(),
        $fields: 'id',
      );
      return result.id!;
    }

    // 1. The file we synced to last time, if it still exists.
    if (existingFileId != null) {
      try {
        return await update(existingFileId);
      } on drive.DetailedApiRequestError catch (error) {
        // The file is gone (deleted, or no longer visible to this account):
        // fall back to search/create instead of failing every sync from now
        // on. Other errors, including 403 rate limits, are reported as-is.
        if (error.status != 404) {
          rethrow;
        }
      }
    }

    // 2. A sync file with this name that the user owns. Different server
    //    names can map to the same file name ("My World" / "My_World"), so
    //    prefer the file whose metadata names this exact server.
    final filesList = await driveApi.files.list(
      q: "name = '$filename' and 'me' in owners and trashed = false",
      spaces: 'drive',
      $fields: 'files(id, name, description)',
    );
    final String? ownedFileId = _pickSyncFileFor(
      serverName,
      filesList.files ?? const <drive.File>[],
    )?.id;
    if (ownedFileId != null && ownedFileId != existingFileId) {
      return update(ownedFileId);
    }

    // 3. Otherwise create a new one.
    final result = await driveApi.files.create(
      drive.File()
        ..name = filename
        ..description = descriptionText
        ..mimeType = 'application/zip',
      uploadMedia: freshMedia(),
      $fields: 'id',
    );
    return result.id!;
  }

  /// The file among [files] that belongs to [serverName]: the one whose
  /// Bifrost metadata names it exactly, otherwise a single file with no
  /// metadata (uploaded by an older version). Null when it's ambiguous, in
  /// which case a new file is created rather than overwriting another
  /// server's backup.
  static drive.File? _pickSyncFileFor(String serverName, List<drive.File> files) {
    final List<drive.File> legacy = <drive.File>[];
    for (final drive.File file in files) {
      final String? recorded = _metadataServerName(file.description);
      if (recorded == serverName) {
        return file;
      }
      if (recorded == null) {
        legacy.add(file);
      }
    }
    return legacy.length == 1 ? legacy.single : null;
  }

  static String? _metadataServerName(String? description) {
    const String marker = 'BifrostMetadata:';
    final int index = description?.indexOf(marker) ?? -1;
    if (index < 0) {
      return null;
    }
    try {
      final Object? decoded = jsonDecode(description!.substring(index + marker.length).trim());
      return decoded is Map<String, dynamic> ? decoded['serverName'] as String? : null;
    } catch (_) {
      return null;
    }
  }

  /// Shares a file with a friend's Gmail.
  ///
  /// With [canEdit] the friend can upload their progress back, which
  /// replaces this backup; without it they can only download the world.
  Future<void> shareWorldFile({
    required String fileId,
    required String friendEmail,
    bool canEdit = true,
  }) async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) {
      throw Exception('User is not authenticated with Google.');
    }

    final permission = drive.Permission()
      ..type = 'user'
      ..role = canEdit ? 'writer' : 'reader'
      ..emailAddress = friendEmail;

    await driveApi.permissions.create(
      permission,
      fileId,
      sendNotificationEmail: true,
    );
  }

  /// Lists all world sync files owned by or shared with the user.
  Future<List<drive.File>> listAvailableWorldSyncFiles() async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) {
      return [];
    }

    final response = await driveApi.files.list(
      q: "name contains 'bifrost_sync_' and mimeType = 'application/zip' and (sharedWithMe = true or 'me' in owners) and trashed = false",
      spaces: 'drive',
      supportsAllDrives: true,
      includeItemsFromAllDrives: true,
      $fields: 'files(id, name, owners(displayName, emailAddress), modifiedTime, size, description)',
    );

    return response.files ?? [];
  }

  /// Downloads a world sync file by ID from Google Drive.
  Future<void> downloadWorldSyncFile({
    required String fileId,
    required File destinationFile,
  }) async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) {
      throw Exception('User is not authenticated with Google.');
    }

    final drive.Media media = await driveApi.files.get(
      fileId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;

    if (destinationFile.existsSync()) {
      destinationFile.deleteSync();
    }
    destinationFile.createSync(recursive: true);

    final sink = destinationFile.openWrite();
    await media.stream.pipe(sink);
  }

  /// Fetches permissions for a file to show who it is shared with.
  Future<List<drive.Permission>> getFilePermissions(String fileId) async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) {
      return [];
    }

    final response = await driveApi.permissions.list(
      fileId,
      $fields: 'permissions(id, emailAddress, role, displayName)',
    );
    return response.permissions ?? [];
  }

  /// Deletes a sharing permission.
  Future<void> revokeSharingPermission({
    required String fileId,
    required String permissionId,
  }) async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) {
      throw Exception('User is not authenticated with Google.');
    }

    await driveApi.permissions.delete(fileId, permissionId);
  }

  /// Fetches the email address of the file's owner.
  Future<String?> getFileOwnerEmail(String fileId) async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) {
      return null;
    }
    try {
      final file = await driveApi.files.get(
        fileId,
        $fields: 'owners(emailAddress)',
      ) as drive.File;
      return file.owners?.first.emailAddress;
    } catch (_) {
      return null;
    }
  }

  /// Fetches a single sync file's metadata by its file ID.
  ///
  /// Returns null only when Drive reports the file doesn't exist (or is no
  /// longer visible to this account). Other failures, such as no network,
  /// throw, so callers don't mistake a bad connection for a deleted file.
  Future<drive.File?> getSyncFileById(String fileId) async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) {
      throw Exception('User is not authenticated with Google.');
    }
    try {
      final file = await driveApi.files.get(
        fileId,
        $fields: 'id, name, owners(displayName, emailAddress), modifiedTime, size, description, trashed',
      ) as drive.File;
      if (file.trashed == true) {
        return null;
      }
      return file;
    } on drive.DetailedApiRequestError catch (error) {
      if (error.status == 404) {
        return null;
      }
      rethrow;
    }
  }

  /// Searches for a single sync file matching the exact filename (escaped and limited to 1 result).
  Future<drive.File?> getSyncFileByName(String filename) async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) {
      return null;
    }
    try {
      final String escaped = filename.replaceAll('\\', '\\\\').replaceAll("'", "\\'");
      final response = await driveApi.files.list(
        q: "name = '$escaped' and mimeType = 'application/zip' and (sharedWithMe = true or 'me' in owners) and trashed = false",
        spaces: 'drive',
        supportsAllDrives: true,
        includeItemsFromAllDrives: true,
        $fields: 'files(id, name, owners(displayName, emailAddress), modifiedTime, size, description)',
        pageSize: 1,
      );
      if (response.files != null && response.files!.isNotEmpty) {
        return response.files!.first;
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}

