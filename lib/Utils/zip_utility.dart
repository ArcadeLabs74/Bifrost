import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';

/// Zips and unzips world folders on a background isolate.
///
/// * Zips are **flat**: entries are relative to the folder being zipped
///   (`level.dat`, `region/r.0.0.mca`), not wrapped in a top-level
///   `world/` folder. Older Bifrost versions wrapped them; readers should use
///   `ServerStorageService.replaceWorld`, which accepts both layouts.
/// * Unzipping streams from disk instead of loading the whole archive into
///   memory, and skips any entry that would land outside the destination
///   folder (for example `../../evil`). This blocks "zip slip" attacks from
///   world files shared through Google Drive.
class ZipUtility {
  const ZipUtility._();

  static Future<void> zipDirectory(Directory sourceDir, File zipFile) async {
    await compute(
      _zipDirectoryIsolate,
      _ZipParams(sourceDirPath: sourceDir.path, zipFilePath: zipFile.path),
    );
  }

  /// Extracts [zipFile] into [destinationDir]. The archive path must end in
  /// `.zip`.
  static Future<void> unzipFile(File zipFile, Directory destinationDir) async {
    await compute(
      _unzipFileIsolate,
      _UnzipParams(
        zipFilePath: zipFile.path,
        destinationDirPath: destinationDir.path,
      ),
    );
  }

  static Future<void> _zipDirectoryIsolate(_ZipParams params) async {
    final ZipFileEncoder encoder = ZipFileEncoder();
    encoder.create(params.zipFilePath);
    try {
      await encoder.addDirectory(
        Directory(params.sourceDirPath),
        includeDirName: false,
      );
    } finally {
      await encoder.close();
    }
  }

  static Future<void> _unzipFileIsolate(_UnzipParams params) async {
    final Directory destinationDir = Directory(params.destinationDirPath);
    if (!destinationDir.existsSync()) {
      destinationDir.createSync(recursive: true);
    }
    // Streams entries from disk and skips any whose path escapes the
    // destination folder or whose symlink points outside it.
    await extractFileToDisk(params.zipFilePath, params.destinationDirPath);
  }
}

class _ZipParams {
  const _ZipParams({required this.sourceDirPath, required this.zipFilePath});

  final String sourceDirPath;
  final String zipFilePath;
}

class _UnzipParams {
  const _UnzipParams({
    required this.zipFilePath,
    required this.destinationDirPath,
  });

  final String zipFilePath;
  final String destinationDirPath;
}
