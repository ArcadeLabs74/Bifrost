import 'dart:io';

import 'package:bifrost/Services/Storage/storage_files.dart';
import 'package:bifrost/Services/server_storage_service.dart';
import 'package:path/path.dart' as path;

/// Reads and writes a server's `server.properties` and `eula.txt`.
class ServerPropertiesStore {
  const ServerPropertiesStore();

  Future<Map<String, String>> readServerProperties(String serverPath) async {
    try {
      final File propertiesFile = File(
        path.join(serverPath, 'server.properties'),
      );
      if (!await propertiesFile.exists()) {
        return <String, String>{};
      }

      return parseProperties(await propertiesFile.readAsString());
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to read server.properties at ${error.path ?? serverPath}: ${error.message}',
      );
    } catch (error) {
      throw ServerStorageException('Unable to read server properties: $error');
    }
  }

  Future<bool> isEulaAccepted(String serverPath) async {
    try {
      final File eulaFile = File(path.join(serverPath, 'eula.txt'));
      if (!await eulaFile.exists()) {
        return false;
      }
      final Map<String, String> eulaProperties = parseProperties(
        await eulaFile.readAsString(),
      );
      return eulaProperties['eula']?.toLowerCase() == 'true';
    } on FileSystemException {
      return false;
    } catch (error) {
      throw ServerStorageException('Unable to read EULA state: $error');
    }
  }

  Future<void> acceptEula(String serverPath) async {
    try {
      final File eulaFile = File(path.join(serverPath, 'eula.txt'));
      await eulaFile.writeAsString('eula=true\n');
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to write eula.txt at ${error.path ?? serverPath}: ${error.message}',
      );
    } catch (error) {
      throw ServerStorageException('Unable to accept EULA: $error');
    }
  }

  Future<void> updateServerProperty({
    required String serverPath,
    required String key,
    required String value,
  }) async {
    try {
      final File propertiesFile = File(
        path.join(serverPath, 'server.properties'),
      );
      if (!await propertiesFile.exists()) {
        throw const ServerStorageException(
          'server.properties is missing for this server.',
        );
      }

      if (key.trim().isEmpty || key.contains(RegExp(r'[=\r\n]'))) {
        throw ServerStorageException('"$key" is not a valid property name.');
      }
      // A line break inside a value would split it across lines and corrupt
      // server.properties.
      value = value.replaceAll(RegExp(r'[\r\n]+'), ' ');

      final List<String> lines = await propertiesFile.readAsLines();
      var updated = false;
      final List<String> nextLines = <String>[
        for (final String line in lines)
          if (propertyLineKey(line) == key) ...<String>[
            '$key=$value',
          ] else ...<String>[
            line,
          ],
      ];

      updated = lines.any((String line) => propertyLineKey(line) == key);
      if (!updated) {
        nextLines.add('$key=$value');
      }

      final pending = File('${propertiesFile.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
      try {
        await pending.writeAsString('${nextLines.join('\n')}\n', flush: true);
        await pending.rename(propertiesFile.path);
      } on FileSystemException {
        if (await pending.exists()) await pending.delete();
        rethrow;
      }
    } on ServerStorageException {
      rethrow;
    } on FileSystemException catch (error) {
      throw ServerStorageException(
        'Unable to update server.properties at ${error.path ?? serverPath}: ${error.message}',
      );
    } catch (error) {
      throw ServerStorageException('Unable to update server property: $error');
    }
  }
}
