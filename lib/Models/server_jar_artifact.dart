import 'dart:io';

import 'package:bifrost/Services/server_storage_service.dart';
import 'package:bifrost/Utils/jar_downloader.dart';

class ServerJarDownloadException implements Exception {
  const ServerJarDownloadException(this.message);

  final String message;

  @override
  String toString() => 'ServerJarDownloadException: $message';
}

class ServerJarArtifact {
  const ServerJarArtifact({
    required this.projectName,
    required this.minecraftVersion,
    required this.fileName,
    required this.downloadUrl,
    this.sha1,
    this.sha256,
    this.buildId,
    this.channel,
  });

  final String projectName;
  final String minecraftVersion;
  final String fileName;
  final Uri downloadUrl;
  final String? sha1;
  final String? sha256;
  final int? buildId;
  final String? channel;
}

class ServerJarDownloadResult {
  const ServerJarDownloadResult({
    required this.artifact,
    required this.destinationFile,
    this.download,
  });

  final ServerJarArtifact artifact;
  final File destinationFile;
  final JarDownloadResult? download;
}

abstract class ServerJarProvider {
  String get serverType;

  Future<List<String>> getAvailableVersions({bool forceRefresh = false});

  Future<ServerJarArtifact> resolveArtifact(String version);

  Future<ServerJarDownloadResult> downloadResolvedArtifact({
    required ServerJarArtifact artifact,
    required ServerStorageResult storage,
    JarDownloadProgress? onProgress,
  });
}
