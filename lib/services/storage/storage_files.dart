/// Small file helpers shared by the storage classes.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;

/// Recursively copies [source] into [destination], copying files in small
/// parallel batches.
Future<void> copyDirectory(Directory source, Directory destination) async {
  if (!await destination.exists()) {
    await destination.create(recursive: true);
  }

  final List<Directory> subdirectories = <Directory>[];
  final List<_FileCopyTask> fileTasks = <_FileCopyTask>[];

  await for (final FileSystemEntity entity in source.list(recursive: false)) {
    final String destinationPath = path.join(
      destination.path,
      path.basename(entity.path),
    );
    if (entity is Directory) {
      subdirectories.add(entity);
    } else if (entity is File) {
      fileTasks.add(_FileCopyTask(source: entity, destinationPath: destinationPath));
    }
  }

  // Copy files in parallel batches to avoid FD exhaustion.
  const int batchSize = 8;
  for (var i = 0; i < fileTasks.length; i += batchSize) {
    final int end = (i + batchSize).clamp(0, fileTasks.length);
    await Future.wait(
      fileTasks.sublist(i, end).map(
        (_FileCopyTask task) => task.source.copy(task.destinationPath),
      ),
    );
  }

  for (final Directory subdirectory in subdirectories) {
    await copyDirectory(
      subdirectory,
      Directory(path.join(destination.path, path.basename(subdirectory.path))),
    );
  }
}

/// Parses `key=value` lines (server.properties, eula.txt). Comments and
/// blank lines are skipped.
Map<String, String> parseProperties(String content) {
  final Map<String, String> properties = <String, String>{};
  for (final String line in const LineSplitter().convert(content)) {
    final String? key = propertyLineKey(line);
    if (key == null) {
      continue;
    }
    final int separatorIndex = line.indexOf('=');
    properties[key] = separatorIndex == -1
        ? ''
        : line.substring(separatorIndex + 1).trim();
  }
  return properties;
}

/// The key of a `key=value` line, or null for comments and blank lines.
String? propertyLineKey(String line) {
  final String trimmedLine = line.trim();
  if (trimmedLine.isEmpty || trimmedLine.startsWith('#')) {
    return null;
  }

  final int separatorIndex = trimmedLine.indexOf('=');
  if (separatorIndex == -1) {
    return trimmedLine;
  }

  return trimmedLine.substring(0, separatorIndex).trim();
}

class _FileCopyTask {
  const _FileCopyTask({required this.source, required this.destinationPath});

  final File source;
  final String destinationPath;
}
