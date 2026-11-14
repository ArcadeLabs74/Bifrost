import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';

class ZipUtility {
  static Future<void> zipDirectory(Directory sourceDir, File zipFile) async {
    await compute(
      _zipDirectoryIsolate,
      _ZipParams(sourceDirPath: sourceDir.path, zipFilePath: zipFile.path),
    );
  }

  static Future<void> unzipFile(File zipFile, Directory destinationDir) async {
    await compute(
      _unzipFileIsolate,
      _UnzipParams(zipFilePath: zipFile.path, destinationDirPath: destinationDir.path),
    );
  }

  static void _zipDirectoryIsolate(_ZipParams params) {
    final ZipFileEncoder encoder = ZipFileEncoder();
    encoder.create(params.zipFilePath);
    encoder.addDirectory(Directory(params.sourceDirPath));
    encoder.close();
  }

  static void _unzipFileIsolate(_UnzipParams params) {
    final Directory destinationDir = Directory(params.destinationDirPath);
    if (!destinationDir.existsSync()) {
      destinationDir.createSync(recursive: true);
    }

    final List<int> bytes = File(params.zipFilePath).readAsBytesSync();
    final Archive archive = ZipDecoder().decodeBytes(bytes);

    for (final ArchiveFile file in archive) {
      final String filename = file.name;
      if (file.isFile) {
        final List<int> data = file.content as List<int>;
        final File outFile = File('${destinationDir.path}/$filename');
        outFile.parent.createSync(recursive: true);
        outFile.writeAsBytesSync(data);
      } else {
        Directory('${destinationDir.path}/$filename').createSync(recursive: true);
      }
    }
  }
}

class _ZipParams {
  const _ZipParams({required this.sourceDirPath, required this.zipFilePath});

  final String sourceDirPath;
  final String zipFilePath;
}

class _UnzipParams {
  const _UnzipParams({required this.zipFilePath, required this.destinationDirPath});

  final String zipFilePath;
  final String destinationDirPath;
}
