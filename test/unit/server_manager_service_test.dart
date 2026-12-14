import 'dart:async';
import 'dart:io';

import 'package:bifrost/Models/action_result.dart';
import 'package:bifrost/Models/add_server_result.dart';
import 'package:bifrost/Models/bifrost_server.dart';
import 'package:bifrost/Models/server_activity.dart';
import 'package:bifrost/Models/server_phase.dart';
import 'package:bifrost/Services/Server/drive_sync_coordinator.dart';
import 'package:bifrost/Services/Server/server_event_notifier.dart';
import 'package:bifrost/Services/Server/server_keys.dart';
import 'package:bifrost/Services/Server/server_monitor.dart';
import 'package:bifrost/Services/Storage/server_settings_file.dart';
import 'package:bifrost/Services/local_runtime_service.dart';
import 'package:bifrost/Services/server_manager_service.dart';
import 'package:bifrost/Services/server_storage_service.dart';
import 'package:bifrost/Utils/local_runtime_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String serverPath = '/servers/survival';

/// Native runtime stand-in. Tests set [status] and [consoleChunks] to script
/// what the "JVM" reports; every call is recorded in [calls].
class FakeRuntime implements LocalRuntimeService {
  LocalServerStatus status = idle();
  final List<String> consoleChunks = <String>[];
  final List<String> calls = <String>[];
  int? lastRuntimeMajor;
  bool failStop = false;
  bool failCommand = false;

  @override
  Future<LocalServerStatus> sendServerCommand(String command) async {
    if (failCommand) throw const LocalRuntimeServiceException('Command failed.');
    return status;
  }
  int _written = 0;

  static LocalServerStatus idle() => statusOf('idle', activePath: null);

  static LocalServerStatus statusOf(
    String state, {
    String? activePath = serverPath,
    String console = '',
    int memoryMb = 0,
  }) {
    return LocalServerStatus(
      state: state,
      activeServerPath: activePath,
      lastExitCode: null,
      lastMessage: null,
      consoleOutput: console,
      memoryUsageMb: memoryMb,
    );
  }

  /// Events tests push in place of the native event stream.
  final StreamController<LocalRuntimeEvent> pushed =
      StreamController<LocalRuntimeEvent>.broadcast();
  int? lastStreamOffset;

  @override
  Stream<LocalRuntimeEvent> serverEvents({required int lastTotalRead}) {
    calls.add('serverEvents');
    lastStreamOffset = lastTotalRead;
    return pushed.stream;
  }

  @override
  Future<LocalServerStatus> getServerStatus() async {
    calls.add('getServerStatus');
    return status;
  }

  @override
  Future<LocalServerStatus> startServer({
    required String serverPath,
    required String jarPath,
    required int maxRamMb,
    int runtimeMajor = 21,
  }) async {
    calls.add('startServer');
    lastRuntimeMajor = runtimeMajor;
    status = statusOf('starting');
    return status;
  }

  @override
  Future<LocalServerStatus> stopServer() async {
    calls.add('stopServer');
    if (failStop) throw const LocalRuntimeServiceException('Stop refused.');
    status = statusOf('stopping');
    return status;
  }

  @override
  Future<LocalConsoleOutput> getServerConsoleOutput(int lastTotalRead) async {
    calls.add('getServerConsoleOutput');
    final String chunk = consoleChunks.isEmpty ? '' : consoleChunks.removeAt(0);
    _written += chunk.length;
    return LocalConsoleOutput(output: chunk, totalWritten: _written, reset: false);
  }

  @override
  void setNotificationCallback({
    required Function() onStart,
    required Function() onStop,
  }) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Disk stand-in: one stored server, launch always succeeds.
class FakeStorage implements ServerStorageService {
  FakeStorage({this.version = '1.21.4', this.type = 'Vanilla'});

  final String version;
  final String type;
  bool failCreate = false;

  @override
  Future<List<Map<String, Object>>> loadStoredServers() async {
    return <Map<String, Object>>[
      <String, Object>{
        'name': 'Survival',
        'version': version,
        'type': type,
        'memory': '2.0 GB',
        'path': serverPath,
      },
    ];
  }

  @override
  Future<ServerLaunchConfig> prepareServerLaunch({
    required String serverPath,
    required String memoryLabel,
  }) async {
    return ServerLaunchConfig(
      serverDirectory: Directory(serverPath),
      jarFilePath: '$serverPath/server.jar',
      maxRamMb: 2048,
      metadataFile: File('$serverPath/bifrost.json'),
    );
  }

  @override
  Future<ServerStorageResult> createServerStructure(AddServerResult server) async {
    throw const ServerStorageException('Disk is full.');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records lifecycle events instead of calling Discord.
class RecordingNotifier extends ServerEventNotifier {
  RecordingNotifier();

  final List<String> transitions = <String>[];

  @override
  Future<String?> onStatusChanged(
    BifrostServer server,
    ServerPhase from,
    ServerPhase to,
  ) async {
    transitions.add('${from.label}->${to.label}');
    return null;
  }

  @override
  Future<String?> onWorldSynced(BifrostServer server, String statusMessage) async => null;
}

/// Lets un-awaited work (like re-attaching to a running server) finish.
Future<void> settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeRuntime runtime;
  late FakeStorage storage;
  late RecordingNotifier events;
  late ServerManagerService manager;

  ServerManagerService build() {
    storage = FakeStorage();
    return ServerManagerService.withDependencies(
      serverStorageService: storage,
      localRuntimeService: runtime,
      eventNotifier: events,
      // No timer or stream: tests call monitorTick() or feed events by hand.
      monitorMode: MonitorMode.manual,
    );
  }

  BifrostServer server() => manager.serverByPath(serverPath)!;

  setUp(() async {
    ServerKeys.clear();
    ServerSettingsFile.clearCache();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    runtime = FakeRuntime();
    events = RecordingNotifier();
    manager = build();
    await manager.loadStoredServers();
    await settle();
  });

  tearDown(() => manager.dispose());

  test('only the first simultaneous launch reserves the JVM', () async {
    final snapshot = server();
    final first = manager.startServer(snapshot);
    expect(await manager.startServer(snapshot), isA<ActionFailure>());
    expect(await first, isA<ActionSuccess>());
    expect(runtime.calls.where((c) => c == 'startServer'), hasLength(1));
    expect(await manager.regenerateWorld(snapshot), isA<ActionFailure>());
    expect((await manager.importWorldFromDirectory(
      server: snapshot, sourcePath: 'unused',
    )).message, contains('Stop'));
  });

  test('world operations exclude start, delete and other mutations until cleanup', () async {
    final gate = Completer<ActionResult>();
    final operation = manager.withWorldOperation(server(), () => gate.future);
    expect(await manager.startServer(server()), isA<ActionFailure>());
    expect(await manager.deleteServer(server()), isA<ActionFailure>());
    expect(await manager.regenerateWorld(server()), isA<ActionFailure>());
    gate.completeError(Exception('disk full'));
    expect((await operation).message, 'disk full');
    expect(await manager.startServer(server()), isA<ActionSuccess>());
  });

  test('a running process is never idle, even after a failed stop', () async {
    await manager.startServer(server());
    runtime.status = FakeRuntime.statusOf('running');
    await manager.monitorTick();
    await manager.monitorTick();
    await expectLater(manager.waitForServerIdle(), throwsA(isA<LocalRuntimeServiceException>()));
    runtime.failStop = true;
    final result = await manager.downloadAndSyncWorldFromGoogleDrive(server(), 'file');
    expect(result.message, 'Stop refused.');
    expect(manager.isSyncing, isFalse);
    expect((await manager.regenerateWorld(server())).message, contains('Stop'));
  });

  test('save command acknowledgement must follow the command', () async {
    runtime.status = FakeRuntime.statusOf('running');
    runtime.consoleChunks.addAll(['old output', '[Server thread/INFO]: Saved the game\n']);
    await manager.confirmSaveCommand(server(), 'save-all flush');
    runtime.failCommand = true;
    await expectLater(manager.confirmSaveCommand(server(), 'save-off'),
      throwsA(isA<LocalRuntimeServiceException>()));
  });

  for (final failed in ['save-off', 'save-all flush', 'snapshot', 'save-on', 'none']) {
    test('backup restores autosave after $failed', () async {
      final calls = <String>[];
      Future<void> step(String name) async {
        calls.add(name);
        if (failed == name) throw Exception('failed $name');
      }
      final backup = DriveSyncCoordinator.withSavingPaused(step, () => step('snapshot'));
      if (failed == 'none') {
        await backup;
      } else {
        await expectLater(backup, throwsA(isA<Exception>()));
      }
      expect(calls.last, 'save-on');
      expect(calls.contains('snapshot'), !['save-off', 'save-all flush'].contains(failed));
    });
  }

  test('loads stored servers as Offline', () {
    expect(manager.isLoadingServers, isFalse);
    expect(manager.servers, hasLength(1));
    expect(server().status, 'Offline');
    expect(manager.isMonitoring, isFalse);
  });

  test('startServer launches with the right Java version and starts monitoring', () async {
    await manager.startServer(server());

    expect(runtime.lastRuntimeMajor, 21);
    expect(server().status, 'Starting');
    expect(server().isBusy, isTrue);
    expect(manager.isMonitoring, isTrue);
    expect(manager.lastStartedServerPath, serverPath);
  });

  test('monitor picks up Running status and online players from the console', () async {
    await manager.startServer(server());
    runtime.status = FakeRuntime.statusOf('running', memoryMb: 900);
    runtime.consoleChunks.add('[12:00:00 INFO]: Steve joined the game\n');

    await manager.monitorTick();

    expect(server().status, 'Running');
    expect(server().consoleLabel, 'Live');
    expect(manager.memoryUsageFor(serverPath), 900);
    expect(manager.onlinePlayersFor(serverPath), <String>['Steve']);
    expect(manager.knownPlayersFor(serverPath), <String>['Steve']);
    expect(manager.consoleOutputFor(serverPath), contains('Steve joined'));
    expect(events.transitions, <String>['Offline->Starting', 'Starting->Running']);
    expect(manager.isMonitoring, isTrue);
  });

  test('monitor keeps running while the server runs and stops after it stops', () async {
    await manager.startServer(server());
    runtime.status = FakeRuntime.statusOf('running');
    await manager.monitorTick(); // status + console
    await manager.monitorTick(); // console only
    await manager.monitorTick(); // status + console
    expect(manager.isMonitoring, isTrue);

    runtime.status = FakeRuntime.statusOf('stopped');
    await manager.monitorTick(); // console only
    await manager.monitorTick(); // status: stopped -> monitor stops

    expect(server().status, 'Stopped');
    expect(manager.isMonitoring, isFalse);
    expect(events.transitions.last, 'Running->Stopped');
  });

  test('detects a crash without any page open', () async {
    await manager.startServer(server());
    runtime.status = FakeRuntime.statusOf('running');
    await manager.monitorTick();

    runtime.status = FakeRuntime.statusOf('error');
    await manager.monitorTick();
    await manager.monitorTick();

    expect(server().status, 'Error');
    expect(server().consoleLabel, 'Crashed');
    expect(manager.isMonitoring, isFalse);
  });

  test('playtime accrues only while players are online and resets at the auto-sync threshold', () async {
    await manager.startServer(server());
    runtime.status = FakeRuntime.statusOf('running');
    await manager.monitorTick();
    expect(manager.playtimeFor(serverPath), 0, reason: 'nobody online yet');

    runtime.consoleChunks.add('[12:00:00 INFO]: Alex joined the game\n');
    await manager.monitorTick(); // console tick: Alex joins
    await manager.monitorTick(); // status tick: +2s
    expect(manager.playtimeFor(serverPath), 2);

    // Auto-sync is disabled in prefs, so reaching the threshold just resets.
    for (var i = 0; i < ServerManagerService.autoSyncPlaytimeSeconds; i++) {
      await manager.monitorTick();
    }
    expect(manager.playtimeFor(serverPath), lessThan(ServerManagerService.autoSyncPlaytimeSeconds));
  });

  test('stopServer clears online players and resumes monitoring', () async {
    await manager.startServer(server());
    runtime.status = FakeRuntime.statusOf('running');
    runtime.consoleChunks.add('Steve joined the game\n');
    await manager.monitorTick();
    expect(manager.onlinePlayersFor(serverPath), isNotEmpty);

    await manager.stopServer(server());

    expect(manager.onlinePlayersFor(serverPath), isEmpty);
    expect(server().status, 'Stopping');
    expect(manager.isMonitoring, isTrue);
  });

  group('push monitor', () {
    test('applies pushed console and status, and stops when the server stops', () async {
      await manager.startServer(server());
      final ServerMonitor monitor = manager.monitor;

      await monitor.handleEvent(LocalStatusEvent(FakeRuntime.statusOf('running', memoryMb: 700)));
      await monitor.handleEvent(const LocalConsoleEvent(LocalConsoleOutput(
        output: '[12:00:00 INFO]: Steve joined the game\n',
        totalWritten: 40,
        reset: false,
      )));

      expect(server().status, 'Running');
      expect(manager.memoryUsageFor(serverPath), 700);
      expect(manager.onlinePlayersFor(serverPath), <String>['Steve']);
      expect(manager.isMonitoring, isTrue);

      await monitor.handleEvent(LocalStatusEvent(FakeRuntime.statusOf('stopped')));
      expect(server().status, 'Stopped');
      expect(manager.isMonitoring, isFalse);
    });

    test('a console reset replaces the buffer', () async {
      await manager.startServer(server());
      final ServerMonitor monitor = manager.monitor;
      await monitor.handleEvent(const LocalConsoleEvent(
        LocalConsoleOutput(output: 'old line\n', totalWritten: 9, reset: false),
      ));
      await monitor.handleEvent(const LocalConsoleEvent(
        LocalConsoleOutput(output: 'new line\n', totalWritten: 9, reset: true),
      ));

      expect(manager.consoleOutputFor(serverPath), isNot(contains('old line')));
      expect(manager.consoleOutputFor(serverPath), contains('new line'));
    });

    test('push mode listens to the stream and falls back to polling on error', () async {
      manager.dispose();
      storage = FakeStorage();
      manager = ServerManagerService.withDependencies(
        serverStorageService: storage,
        localRuntimeService: runtime,
        eventNotifier: events,
        monitorInterval: const Duration(hours: 1),
      );
      await manager.loadStoredServers();
      await settle();

      await manager.startServer(server());
      expect(runtime.calls, contains('serverEvents'));
      expect(manager.monitor.activeMode, MonitorMode.push);

      runtime.pushed.add(LocalStatusEvent(FakeRuntime.statusOf('running')));
      await settle();
      expect(server().status, 'Running');

      runtime.pushed.addError(Exception('no plugin'));
      await settle();
      expect(manager.monitor.activeMode, MonitorMode.poll);
      expect(manager.isMonitoring, isTrue);
    });
  });

  test('re-attaches to a server the foreground service kept running', () async {
    manager.dispose();
    runtime.status = FakeRuntime.statusOf('running');
    manager = build();

    await manager.loadStoredServers();
    await settle();

    expect(server().status, 'Running');
    expect(manager.isMonitoring, isTrue);
  });

  test('createServer reports storage failures', () async {
    final ActionResult result = await manager.createServer(
      const AddServerResult(
        name: 'New',
        version: '1.21.4',
        serverType: 'Vanilla',
        memoryLabel: '2.0 GB',
      ),
    );

    expect(result, isA<ActionFailure>());
    expect(result.message, 'Disk is full.');
    expect(manager.lastErrorMessage, 'Disk is full.');
    expect(manager.isCreatingServer, isFalse);
  });

  test('createAndSyncServerFromSharedFile stops when creation fails', () async {
    final ActionResult result = await manager.createAndSyncServerFromSharedFile(
      name: 'Shared',
      version: '1.21.4',
      type: 'Vanilla',
      memoryLabel: '2.0 GB',
      fileId: 'abc',
    );

    expect(result, isA<ActionFailure>());
    expect(result.message, 'Disk is full.');
    expect(manager.isSyncing, isFalse);
  });

  test('generateUniqueServerName adds a suffix for taken names', () {
    expect(manager.generateUniqueServerName('Creative'), 'Creative');
    expect(manager.generateUniqueServerName('Survival'), 'Survival (2)');
    expect(manager.generateUniqueServerName('survival'), 'survival (2)');
  });

  test('sendServerCommand records history and returns a typed result', () async {
    await manager.startServer(server());
    runtime.status = FakeRuntime.statusOf('running');
    await manager.monitorTick();

    final ActionResult empty = await manager.sendServerCommand(server: server(), command: '  ');
    expect(empty, isA<ActionFailure>());
    expect(manager.commandHistoryFor(serverPath), isEmpty);
  });

  group('lifecycle guards', () {
    test('starting a server that is already running is refused', () async {
      await manager.startServer(server());
      runtime.status = FakeRuntime.statusOf('running');
      await manager.monitorTick();
      runtime.calls.clear();

      final ActionResult result = await manager.startServer(server());

      expect(result, isA<ActionFailure>());
      expect(runtime.calls, isNot(contains('startServer')));
      expect(server().phase, ServerPhase.running);
    });

    test('a running server cannot be deleted', () async {
      await manager.startServer(server());
      runtime.status = FakeRuntime.statusOf('running');
      await manager.monitorTick();

      final ActionResult result = await manager.deleteServer(server());

      expect(result, isA<ActionFailure>());
      expect(manager.servers, hasLength(1));
    });

    test('restart is refused unless the server is running', () async {
      final ActionResult result = await manager.restartServer(server());

      expect(result, isA<ActionFailure>());
      expect(server().phase, ServerPhase.offline);
    });

    test('Drive upload is refused while the server is starting', () async {
      await manager.startServer(server());

      final ActionResult result = await manager.syncWorldToGoogleDrive(server());

      expect(result, isA<ActionFailure>());
      expect(manager.isSyncing, isFalse);
    });
  });

  test('activity log records status changes and refused actions', () async {
    await manager.startServer(server());
    runtime.status = FakeRuntime.statusOf('running');
    await manager.monitorTick();
    await manager.deleteServer(server());

    final List<String> log = manager
        .activityFor(serverPath)
        .map((ServerActivity a) => a.message)
        .toList();
    expect(log.first, contains('before deleting'));
    expect(log, containsAll(<String>['Status: Starting', 'Status: Running']));
  });
}
