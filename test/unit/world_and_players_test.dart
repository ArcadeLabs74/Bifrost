import 'dart:convert';
import 'dart:io';

import 'package:bifrost/Services/Server/player_uuid_resolver.dart';
import 'package:bifrost/Services/Server/server_keys.dart';
import 'package:bifrost/Services/Server/server_preferences.dart';
import 'package:bifrost/Services/Storage/server_settings_file.dart';
import 'package:bifrost/Services/device_service.dart';
import 'package:bifrost/Services/server_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory serverDir;
  const ServerStorageService storage = ServerStorageService();

  File fileIn(String relative) => File(path.join(serverDir.path, relative));

  Future<void> writeWorld(Directory dir, String marker) async {
    await dir.create(recursive: true);
    await File(path.join(dir.path, 'level.dat')).writeAsString(marker);
    await Directory(path.join(dir.path, 'region')).create();
    await File(path.join(dir.path, 'region', 'r.0.0.mca')).writeAsString(marker);
  }

  setUp(() async {
    ServerSettingsFile.clearCache();
    serverDir = await Directory.systemTemp.createTemp('bifrost_test_');
    await fileIn('server.properties').writeAsString('level-name=world\nonline-mode=true\n');
    await writeWorld(Directory(path.join(serverDir.path, 'world')), 'old');
  });

  tearDown(() async {
    if (await serverDir.exists()) {
      await serverDir.delete(recursive: true);
    }
  });

  test('failed seed commit restores the original live world', () async {
    await fileIn('server.properties').delete();
    await expectLater(storage.regenerateWorldWithRandomSeed(serverDir.path),
        throwsA(isA<ServerStorageException>()));
    expect(await fileIn('world/level.dat').readAsString(), 'old');
  });

  test('regeneration commits a seed and retains a complete backup', () async {
    final result = await storage.regenerateWorldWithRandomSeed(serverDir.path);
    expect(await Directory(path.join(serverDir.path, 'world')).exists(), isFalse);
    expect(await File(path.join(result.backupPath!, 'level.dat')).readAsString(), 'old');
    expect(await fileIn('server.properties').readAsString(), contains('level-seed=${result.seed}'));
  });

  group('replaceWorld', () {
    test('swaps in a flat world and backs up the old one', () async {
      final String? backup = await storage.replaceWorld(
        serverPath: serverDir.path,
        fill: (Directory staging) => writeWorld(staging, 'new'),
      );

      expect(await fileIn('world/level.dat').readAsString(), 'new');
      expect(backup, isNotNull);
      expect(await File(path.join(backup!, 'level.dat')).readAsString(), 'old');
    });

    test('unwraps a world zipped inside a single folder (older Bifrost zips)', () async {
      await storage.replaceWorld(
        serverPath: serverDir.path,
        fill: (Directory staging) =>
            writeWorld(Directory(path.join(staging.path, 'world')), 'wrapped'),
      );

      expect(await fileIn('world/level.dat').readAsString(), 'wrapped');
      expect(await fileIn('world/world').exists(), isFalse);
    });

    test('keeps the current world when the new data is not a world', () async {
      await expectLater(
        storage.replaceWorld(
          serverPath: serverDir.path,
          fill: (Directory staging) =>
              File(path.join(staging.path, 'readme.txt')).writeAsString('hi'),
        ),
        throwsA(isA<ServerStorageException>()),
      );

      expect(await fileIn('world/level.dat').readAsString(), 'old');
    });

    test('keeps the current world when filling fails halfway', () async {
      await expectLater(
        storage.replaceWorld(
          serverPath: serverDir.path,
          fill: (Directory staging) async {
            await writeWorld(staging, 'partial');
            throw const FileSystemException('download interrupted');
          },
        ),
        throwsA(isA<ServerStorageException>()),
      );

      expect(await fileIn('world/level.dat').readAsString(), 'old');
    });

    test('leaves no staging folders behind', () async {
      await storage.replaceWorld(
        serverPath: serverDir.path,
        fill: (Directory staging) => writeWorld(staging, 'new'),
      );

      final List<String> hidden = serverDir
          .listSync()
          .map((FileSystemEntity e) => path.basename(e.path))
          .where((String name) => name.startsWith('.bifrost'))
          .toList();
      expect(hidden, isEmpty);
    });
  });

  group('resolveWorldDirectoryPath', () {
    test('rejects a level-name that escapes the server folder', () async {
      await fileIn('server.properties').writeAsString('level-name=../../elsewhere\n');

      await expectLater(
        storage.resolveWorldDirectoryPath(serverDir.path),
        throwsA(isA<ServerStorageException>()),
      );
    });
  });

  group('player access files', () {
    test('refuses to overwrite a list it cannot parse', () async {
      await fileIn('whitelist.json').writeAsString('{ not json');

      await expectLater(
        storage.addPlayerAccessEntryOffline(
          serverPath: serverDir.path,
          storageKey: 'whitelist',
          value: 'Steve',
          uuid: PlayerUuidResolver.offlineUuid('Steve'),
        ),
        throwsA(isA<ServerStorageException>()),
      );
      expect(await fileIn('whitelist.json').readAsString(), '{ not json');
    });

    test('writes the UUID with the entry', () async {
      await storage.addPlayerAccessEntryOffline(
        serverPath: serverDir.path,
        storageKey: 'ops',
        value: 'Steve',
        uuid: '5627dd98-e6be-3c21-b8a8-e92344183641',
      );

      final List<dynamic> ops =
          jsonDecode(await fileIn('ops.json').readAsString()) as List<dynamic>;
      expect(ops.single['uuid'], '5627dd98-e6be-3c21-b8a8-e92344183641');
      expect(ops.single['name'], 'Steve');
    });
  });

  group('updateServerProperty', () {
    test('a line break in a value cannot add extra properties', () async {
      await storage.updateServerProperty(
        serverPath: serverDir.path,
        key: 'motd',
        value: 'Hello\nonline-mode=false',
      );

      final Map<String, String> props = await storage.readServerProperties(serverDir.path);
      expect(props['online-mode'], 'true');
      expect(props['motd'], 'Hello online-mode=false');
    });
  });

  group('PlayerUuidResolver', () {
    test('offline UUIDs match the Minecraft server', () {
      expect(PlayerUuidResolver.offlineUuid('Notch'), 'b50ad385-829d-3141-a216-7e7d7539ba7f');
      expect(PlayerUuidResolver.offlineUuid('Steve'), '5627dd98-e6be-3c21-b8a8-e92344183641');
      expect(PlayerUuidResolver.offlineUuid('jeb_'), 'a762f560-4fce-3236-812a-b80efff0b62b');
    });

    test('formatUuid adds dashes', () {
      expect(
        PlayerUuidResolver.formatUuid('069A79F444E94726A5BEFCA90E38AAF5'),
        '069a79f4-44e9-4726-a5be-fca90e38aaf5',
      );
    });

    test('offline mode resolves without network', () async {
      final ResolvedPlayer player =
          await const PlayerUuidResolver().resolve('Notch', onlineMode: false);
      expect(player.uuid, 'b50ad385-829d-3141-a216-7e7d7539ba7f');
    });

    test('rejects invalid names', () async {
      await expectLater(
        const PlayerUuidResolver().resolve('not a name!', onlineMode: false),
        throwsA(isA<PlayerUuidException>()),
      );
    });
  });

  group('ServerPreferences.clearServer', () {
    test('deletes the settings file and only this server\'s leftover keys', () async {
      final String a = serverDir.path;
      SharedPreferences.setMockInitialValues(<String, Object>{
        'gdrive_file_id_$a': 'legacy-a',
        'known_player_uuid_${a}_steve': 'uuid',
        'gdrive_file_id_/s/b': 'file-b',
        'last_started_server_path': a,
        'app_theme': 'teal',
      });
      await const ServerPreferences().setAutoSyncEnabled(a, true);
      expect(fileIn(ServerSettingsFile.fileName).existsSync(), isTrue);

      await const ServerPreferences().clearServer(a);

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), <String>{'gdrive_file_id_/s/b', 'app_theme'});
      expect(fileIn(ServerSettingsFile.fileName).existsSync(), isFalse);
      expect(await const ServerPreferences().isAutoSyncEnabled(a), isFalse);
    });
  });

  group('server settings file', () {
    test('values are written to bifrost_settings.json in the server folder', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      const ServerPreferences prefs = ServerPreferences();
      await prefs.setAutoSyncEnabled(serverDir.path, true);
      await prefs.mergeKnownPlayers(serverDir.path, <String>['Steve', 'alex']);
      await prefs.savePlayerUuid(serverDir.path, 'Steve', 'uuid-1');

      final Map<String, dynamic> json = jsonDecode(
        await fileIn(ServerSettingsFile.fileName).readAsString(),
      ) as Map<String, dynamic>;
      expect(json['gdrive_autosync'], isTrue);
      expect(json['known_players'], <String>['alex', 'Steve']);
      expect(json['known_player_uuids'], <String, String>{'steve': 'uuid-1'});

      // A fresh read (new app session) comes from disk.
      ServerSettingsFile.clearCache();
      expect(await prefs.loadPlayerUuid(serverDir.path, 'STEVE'), 'uuid-1');
      expect(await prefs.isAutoSyncEnabled(serverDir.path), isTrue);
    });

    test('concurrent updates are not lost', () async {
      const ServerPreferences prefs = ServerPreferences();
      await Future.wait(<Future<void>>[
        for (int i = 0; i < 20; i++) prefs.savePlayerUuid(serverDir.path, 'p$i', 'u$i'),
      ]);
      ServerSettingsFile.clearCache();
      for (int i = 0; i < 20; i++) {
        expect(await prefs.loadPlayerUuid(serverDir.path, 'p$i'), 'u$i');
      }
    });

    test('an unreadable file is treated as empty instead of crashing', () async {
      await fileIn(ServerSettingsFile.fileName).writeAsString('{not json');
      expect(await const ServerPreferences().loadDriveFileId(serverDir.path), isNull);
    });
  });

  group('DeviceService.maxServerRamMb', () {
    test('leaves room for Android', () {
      expect(DeviceService.maxServerRamMb(2048), 512);
      expect(DeviceService.maxServerRamMb(4096), 2560);
      expect(DeviceService.maxServerRamMb(6144), 4608);
      expect(DeviceService.maxServerRamMb(8192), 6144);
      expect(DeviceService.maxServerRamMb(12288), 9216);
    });
  });

  group('moving servers to a new folder', () {
    test('moves the folder and rewrites stored paths, including the jar', () async {
      final Directory newBase = await Directory.systemTemp.createTemp('bifrost_newbase_');
      addTearDown(() => newBase.delete(recursive: true));
      final String jar = path.join(serverDir.path, 'jars', 'server.jar');
      await File(jar).create(recursive: true);
      await fileIn('bifrost_server.json').writeAsString(jsonEncode(<String, Object?>{
        'name': 'Survival',
        'paths': <String, String>{'root': serverDir.path},
        'download': <String, Object?>{'path': jar, 'downloadUrl': 'https://example.com/server.jar'},
      }));

      final String moved = await storage.moveServerFolder(
        serverPath: serverDir.path,
        newBaseDirectoryPath: newBase.path,
      );

      expect(await serverDir.exists(), isFalse);
      final Map<String, dynamic> metadata = jsonDecode(
        await File(path.join(moved, 'bifrost_server.json')).readAsString(),
      ) as Map<String, dynamic>;
      expect(metadata['paths']['root'], moved);
      expect(metadata['download']['path'], path.join(moved, 'jars', 'server.jar'));
      expect(metadata['download']['downloadUrl'], 'https://example.com/server.jar');
      expect(await File(path.join(moved, 'world', 'level.dat')).exists(), isTrue);
      expect(await storage.listServerFolders(newBase.path), <String>[moved]);
    });

    test('settings follow the server', () async {
      final Directory newBase = await Directory.systemTemp.createTemp('bifrost_newbase_');
      addTearDown(() => newBase.delete(recursive: true));
      SharedPreferences.setMockInitialValues(<String, Object>{
        'last_started_server_path': serverDir.path,
      });
      const ServerPreferences prefs = ServerPreferences();
      await prefs.setAutoSyncEnabled(serverDir.path, true);
      await prefs.mergeKnownPlayers(serverDir.path, <String>['Steve']);

      final String moved = await storage.moveServerFolder(
        serverPath: serverDir.path,
        newBaseDirectoryPath: newBase.path,
      );
      await prefs.moveServer(serverDir.path, moved);

      expect(await prefs.isAutoSyncEnabled(moved), isTrue);
      expect(await prefs.loadKnownPlayers(moved), <String>['Steve']);
      final SharedPreferences shared = await SharedPreferences.getInstance();
      expect(shared.getString('last_started_server_path'), moved);
    });
  });

  group('stable server ids', () {
    tearDown(ServerKeys.clear);

    test('unregistered paths keep using the path for legacy keys', () {
      expect(ServerKeys.of('/servers/a'), '/servers/a');
      expect(ServerPreferences.driveFileIdKey('/servers/a'), 'gdrive_file_id_/servers/a');
    });

    test('values older versions saved in SharedPreferences move into the file once', () async {
      final String a = serverDir.path;
      SharedPreferences.setMockInitialValues(<String, Object>{
        // Saved under the folder path (oldest versions)...
        'gdrive_file_id_$a': 'file-1',
        'known_player_uuid_${a}_steve': 'uuid-1',
        // ...and under the stable id (previous version).
        'discord_webhook_url_sid:abc123': 'https://example.com/hook',
        'known_players_sid:abc123': <String>['Steve'],
        'gdrive_autosync_sid:abc123': true,
        // Another server's value is left alone.
        'gdrive_file_id_/servers/b': 'file-2',
      });
      ServerKeys.register(a, 'abc123');

      await const ServerPreferences().adoptStableKeys(a);
      await const ServerPreferences().adoptStableKeys(a); // no-op

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), <String>{'gdrive_file_id_/servers/b'});

      ServerSettingsFile.clearCache();
      const ServerPreferences server = ServerPreferences();
      expect(await server.loadDriveFileId(a), 'file-1');
      expect(await server.loadPlayerUuid(a, 'Steve'), 'uuid-1');
      expect(await server.loadKnownPlayers(a), <String>['Steve']);
      expect(await server.isAutoSyncEnabled(a), isTrue);
      final Map<String, dynamic> json = jsonDecode(
        await fileIn(ServerSettingsFile.fileName).readAsString(),
      ) as Map<String, dynamic>;
      expect(json['discord_webhook_url'], 'https://example.com/hook');
    });

    test('new ids are random 32-character hex strings', () {
      final String a = ServerKeys.newId();
      expect(a, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(ServerKeys.newId(), isNot(a));
    });
  });
}
