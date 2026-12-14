import 'dart:async';
import 'dart:io';
import 'package:googleapis/drive/v3.dart' as drive;

import 'package:bifrost/Models/google_drive_user.dart';

export 'package:bifrost/Models/google_drive_user.dart';

class GoogleDriveSyncService {
  static const bool isAvailable = false;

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

  GoogleDriveUser? get currentUser => null;
  
  Stream<GoogleDriveUser?> get onCurrentUserChanged => const Stream<GoogleDriveUser?>.empty();

  Future<GoogleDriveUser?> signIn() async {
    throw Exception('Cloud Sync is not available in the F-Droid FOSS build of Bifrost.');
  }

  Future<GoogleDriveUser?> signInSilently() async {
    return null;
  }

  Future<void> signOut() async {}

  Future<bool> ensureWriteAccess() async => false;

  Future<String> uploadWorldSyncFile({
    required String serverName,
    required File zipFile,
    required String localWorldPath,
    required String version,
    required String type,
    required String memoryLabel,
    String? existingFileId,
  }) async {
    throw Exception('Cloud Sync is not available in this FOSS build.');
  }

  Future<void> shareWorldFile({
    required String fileId,
    required String friendEmail,
    bool canEdit = true,
  }) async {
    throw Exception('Cloud Sync is not available in this FOSS build.');
  }

  Future<List<drive.File>> listAvailableWorldSyncFiles() async => [];

  Future<void> downloadWorldSyncFile({
    required String fileId,
    required File destinationFile,
  }) async {
    throw Exception('Cloud Sync is not available in this FOSS build.');
  }

  Future<List<drive.Permission>> getFilePermissions(String fileId) async => [];

  Future<void> revokeSharingPermission({
    required String fileId,
    required String permissionId,
  }) async {
    throw Exception('Cloud Sync is not available in this FOSS build.');
  }

  Future<String?> getFileOwnerEmail(String fileId) async => null;

  Future<drive.File?> getSyncFileById(String fileId) async => null;

  Future<drive.File?> getSyncFileByName(String filename) async => null;
}
