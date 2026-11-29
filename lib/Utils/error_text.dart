import 'package:bifrost/Models/server_jar_artifact.dart';
import 'package:bifrost/Services/Server/player_uuid_resolver.dart';
import 'package:bifrost/Services/battery_optimization_service.dart';
import 'package:bifrost/Services/file_manager_service.dart';
import 'package:bifrost/Services/local_runtime_service.dart';
import 'package:bifrost/Services/server_storage_service.dart';
import 'package:bifrost/Services/storage_access_service.dart';
import 'package:bifrost/Utils/jar_downloader.dart';
import 'package:flutter/services.dart';

/// Turns any error into a message fit to show a user.
///
/// Bifrost's own exceptions carry a readable `message`; this returns it
/// without the class-name prefix their `toString()` adds
/// (`ServerStorageException: …`). Plain `Exception('…')` loses its
/// `Exception: ` prefix. Use this instead of `error.toString()` in the UI.
String describeError(Object error) {
  final String? message = switch (error) {
    ServerStorageException(:final String message) => message,
    LocalRuntimeServiceException(:final String message) => message,
    ServerJarDownloadException(:final String message) => message,
    JarDownloadException(:final String message) => message,
    PlayerUuidException(:final String message) => message,
    StorageAccessException(:final String message) => message,
    BatteryOptimizationException(:final String message) => message,
    FileManagerServiceException(:final String message) => message,
    PlatformException(:final String? message) => message,
    _ => null,
  };
  if (message != null && message.trim().isNotEmpty) {
    return message.trim();
  }

  final String text = error.toString();
  for (final String prefix in const <String>['Exception: ', 'Bad state: ']) {
    if (text.startsWith(prefix)) {
      return text.substring(prefix.length);
    }
  }
  return text;
}
