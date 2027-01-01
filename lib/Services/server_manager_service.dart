import 'dart:async';
import 'dart:io';

import 'package:bifrost/Models/action_result.dart';
import 'package:bifrost/Models/add_server_result.dart';
import 'package:bifrost/Models/bifrost_server.dart';
import 'package:bifrost/Models/player_record.dart';
import 'package:bifrost/Models/server_activity.dart';
import 'package:bifrost/Models/server_jar_artifact.dart';
import 'package:bifrost/Models/server_phase.dart';
import 'package:bifrost/Services/Server/console_parser.dart';
import 'package:bifrost/Services/Server/drive_sync_coordinator.dart';
import 'package:bifrost/Services/Server/java_runtime_resolver.dart';
import 'package:bifrost/Services/Server/player_uuid_resolver.dart';
import 'package:bifrost/Services/Server/server_event_notifier.dart';
import 'package:bifrost/Services/Server/server_creator.dart';
import 'package:bifrost/Services/Server/server_keys.dart';
import 'package:bifrost/Services/Server/server_monitor.dart';
import 'package:bifrost/Services/Server/server_preferences.dart';
import 'package:bifrost/Services/Server/server_session.dart';
import 'package:bifrost/Services/Server/server_state_labels.dart';
import 'package:bifrost/Services/google_drive_sync_service.dart';
import 'package:bifrost/Services/local_runtime_service.dart';
import 'package:bifrost/Services/paper_jar_service.dart';
import 'package:bifrost/Services/server_storage_service.dart';
import 'package:bifrost/Services/vanilla_jar_service.dart';
import 'package:bifrost/Utils/error_text.dart';
import 'package:bifrost/Utils/local_runtime_models.dart';
import 'package:flutter/foundation.dart';

export 'package:bifrost/Services/Server/server_creator.dart'
    show ServerCreateCancelledException;

/// The app's single source of truth for servers and their runtime state.
///
/// Pages call methods here and rebuild when it calls `notifyListeners()`.
/// The real work is delegated:
///
/// * [ServerStorageService] – files on disk (server folders, properties, worlds)
/// * [LocalRuntimeService] – the native JVM over a platform channel
/// * [ServerJarProvider]s – resolving and downloading Vanilla / Paper jars
/// * [ServerPreferences] – small values in SharedPreferences
/// * [ServerEventNotifier] – Discord webhooks
/// * [ConsoleParser], [JavaRuntimeResolver] – pure logic
/// * [ServerPhase], [ServerCreationStage], [SyncActivity] – the explicit state
///   machines (see `docs/STATE_MACHINES.md`)
///
/// Per-server state lives in one [ServerSession] per server path.
///
/// While any server's JVM is active, a single monitor timer refreshes status
/// and console output. Pages don't need their own timers. See
/// `docs/ARCHITECTURE.md` for the full picture.
class ServerManagerService extends ChangeNotifier
    implements ServerMonitorHost, DriveSyncHost {
  /// The shared app-wide instance. Every page uses this.
  factory ServerManagerService() =>
      _shared ??= ServerManagerService.withDependencies();

  static ServerManagerService? _shared;

  /// Builds an instance with explicit dependencies. Tests use this to pass
  /// fakes; the app always goes through the default factory.
  ServerManagerService.withDependencies({
    ServerJarProvider vanillaJarProvider = const OfficialServerDownloadService(),
    ServerJarProvider paperJarProvider = const PaperJarService(),
    ServerStorageService serverStorageService = const ServerStorageService(),
    LocalRuntimeService localRuntimeService = const LocalRuntimeService(),
    ServerPreferences preferences = const ServerPreferences(),
    ServerEventNotifier eventNotifier = const ServerEventNotifier(),
    PlayerUuidResolver playerUuidResolver = const PlayerUuidResolver(),
    GoogleDriveSyncService? googleDriveSyncService,
    Duration monitorInterval = const Duration(seconds: 1),
    MonitorMode monitorMode = MonitorMode.push,
  }) : _storage = serverStorageService,
       _runtime = localRuntimeService,
       _preferences = preferences,
       _events = eventNotifier,
       _uuidResolver = playerUuidResolver,
       _driveOverride = googleDriveSyncService {
    _monitor = ServerMonitor(
      runtime: localRuntimeService,
      host: this,
      mode: monitorMode,
      interval: monitorInterval,
    );
    _creator = ServerCreator(
      storage: serverStorageService,
      vanillaJarProvider: vanillaJarProvider,
      paperJarProvider: paperJarProvider,
    )..addListener(notifyListeners);
    driveSync = DriveSyncCoordinator(
      host: this,
      storage: serverStorageService,
      preferences: preferences,
      events: eventNotifier,
      drive: () => _drive,
    )..addListener(notifyListeners);
    _runtime.setNotificationCallback(
      onStart: () => _withLastStartedServer(startServer),
      onStop: () => _withLastStartedServer(stopServer),
    );
  }

  final ServerStorageService _storage;
  final LocalRuntimeService _runtime;
  final ServerPreferences _preferences;
  final ServerEventNotifier _events;
  final PlayerUuidResolver _uuidResolver;
  final GoogleDriveSyncService? _driveOverride;
  late final ServerMonitor _monitor;
  late final ServerCreator _creator;

  /// Google Drive upload/restore. Its changes are forwarded to this
  /// notifier's listeners.
  late final DriveSyncCoordinator driveSync;

  /// Resolved lazily so tests never touch Google Sign-In unless they inject it.
  GoogleDriveSyncService get _drive =>
      _driveOverride ?? GoogleDriveSyncService.instance;

  /// Seconds of play with players online before an auto-sync is triggered.
  static const int autoSyncPlaytimeSeconds = 300;

  // ------------------------------------------------------------------ state

  final List<BifrostServer> _servers = <BifrostServer>[];
  final Map<String, ServerSession> _sessions = <String, ServerSession>{};

  ServerSession _session(String serverPath) =>
      _sessions.putIfAbsent(serverPath, ServerSession.new);

  bool isLoadingServers = true;

  /// Why the server list couldn't be read (for example, storage access was
  /// revoked), or null after a successful load. Unlike [lastErrorMessage]
  /// this is only about loading, so the home screen can show it instead of
  /// "No servers yet".
  String? loadErrorMessage;

  /// Which step of creating a server is running (idle when none).
  ServerCreationStage get creationStage => _creator.stage;

  bool get isCreatingServer => _creator.isCreating;

  String? get activeDownloadServerName => _creator.serverName;
  String? get activeDownloadFileName => _creator.fileName;
  int get downloadedBytes => _creator.downloadedBytes;
  int? get totalDownloadBytes => _creator.totalBytes;

  String? lastErrorMessage;

  /// What Google Drive sync is doing right now. Only one sync at a time.
  SyncActivity get syncActivity => driveSync.activity;

  bool get isSyncing => driveSync.isSyncing;

  String? _lastStartedServerPath;
  String? get lastStartedServerPath => _lastStartedServerPath;

  // --------------------------------------------------------------- queries

  List<BifrostServer> get servers => List<BifrostServer>.unmodifiable(_servers);

  BifrostServer? serverByPath(String serverPath) {
    for (final BifrostServer server in _servers) {
      if (server.path == serverPath) {
        return server;
      }
    }
    return null;
  }

  String consoleOutputFor(String serverPath) =>
      _sessions[serverPath]?.consoleOutput ?? '';

  ({int generation, int lines}) consoleCursorFor(String serverPath) =>
      _sessions[serverPath]?.consoleCursor ?? (generation: 0, lines: 0);

  bool hasReportedWorldLoadingFor(String serverPath) =>
      _sessions[serverPath]?.hasReportedWorldLoading ?? false;

  List<String> knownPlayersFor(String serverPath) =>
      _sessions[serverPath]?.sortedKnownPlayers ?? <String>[];

  List<String> onlinePlayersFor(String serverPath) =>
      _sessions[serverPath]?.sortedOnlinePlayers ?? <String>[];

  int playtimeFor(String serverPath) =>
      _sessions[serverPath]?.playtimeSeconds ?? 0;

  DateTime? lastSyncTimeFor(String serverPath) =>
      _sessions[serverPath]?.lastSyncTime;

  /// Recent events for a server, newest first (status changes, failures,
  /// Drive sync results, Discord problems).
  List<ServerActivity> activityFor(String serverPath) =>
      List<ServerActivity>.unmodifiable(_sessions[serverPath]?.activity ?? const <ServerActivity>[]);

  void _logActivity(String serverPath, String message, {bool isError = false}) {
    _session(serverPath).addActivity(
      ServerActivity(at: DateTime.now(), message: message, isError: isError),
    );
    notifyListeners();
  }

  /// Logs [error] (from a notifier) if there was one.
  void _logIfFailed(String serverPath, String? error) {
    if (error != null) {
      _logActivity(serverPath, error, isError: true);
    }
  }

  /// Terminal commands sent to this server, newest first.
  List<String> commandHistoryFor(String serverPath) =>
      List<String>.unmodifiable(_sessions[serverPath]?.commandHistory ?? const <String>[]);

  int memoryUsageFor(String serverPath) =>
      _sessions[serverPath]?.memoryUsageMb ?? 0;

  double? get downloadProgress {
    final int? total = totalDownloadBytes;
    if (total == null || total <= 0) {
      return null;
    }
    return (downloadedBytes / total).clamp(0, 1).toDouble();
  }

  bool serverExistsWithName(String name) {
    return _servers.any(
      (BifrostServer s) => s.name.toLowerCase() == name.toLowerCase(),
    );
  }

  String generateUniqueServerName(String baseName) {
    if (!serverExistsWithName(baseName)) return baseName;
    int suffix = 2;
    while (serverExistsWithName('$baseName ($suffix)')) {
      suffix++;
    }
    return '$baseName ($suffix)';
  }

  // ------------------------------------------------- loading and creating

  Future<void> loadStoredServers() async {
    _lastStartedServerPath = await _preferences.loadLastStartedServerPath();
    try {
      final List<Map<String, Object>> storedServers =
          await _storage.loadStoredServers();

      _servers
        ..clear()
        ..addAll(storedServers.map(BifrostServer.fromStorageMap));
      lastErrorMessage = null;
      loadErrorMessage = null;

      for (final BifrostServer server in _servers) {
        // Settings are keyed by the server's stable id; move any saved by
        // older versions under the folder path (no-op after the first run).
        ServerKeys.register(server.path, server.id);
        await _preferences.adoptStableKeys(server.path);
        _session(server.path).lastSyncTime =
            await _preferences.loadLastSyncTime(server.path);
      }
    } on ServerStorageException catch (error) {
      lastErrorMessage = error.message;
      loadErrorMessage = error.message;
    } finally {
      isLoadingServers = false;
      notifyListeners();
    }

    // If the app was killed while the foreground service kept a server
    // running, pick its status back up instead of showing it as Offline.
    unawaited(_reattachToActiveServer());
  }

  void cancelCreateServer() => _creator.cancel();

  /// Creates the server folder and downloads its jar.
  /// On failure [lastErrorMessage] is set too.
  Future<ActionResult> createServer(AddServerResult newServer) async {
    lastErrorMessage = null;
    final ActionResult result = await _creator.create(
      newServer,
      onCreated: loadStoredServers,
    );
    if (result is ActionFailure) {
      lastErrorMessage = result.message;
      notifyListeners();
    }
    return result;
  }

  /// Moves every server found in [oldBasePath] into the current servers
  /// folder (Settings), carrying their saved settings along. Returns a
  /// summary for the user.
  Future<ActionResult> moveServersFrom(String oldBasePath) async {
    final BifrostServer? running = _servers
        .where((BifrostServer s) => s.isOnline || s.isBusy)
        .firstOrNull;
    if (running != null) {
      return ActionFailure('Stop ${running.name} before moving servers.');
    }
    final String newBasePath = await _storage.resolveBaseDirectoryPath();
    final List<String> folders = await _storage.listServerFolders(oldBasePath);
    int moved = 0;
    final List<String> failures = <String>[];
    for (final String folder in folders) {
      try {
        final String newPath = await _storage.moveServerFolder(
          serverPath: folder,
          newBaseDirectoryPath: newBasePath,
        );
        ServerKeys.copy(folder, newPath);
        await _preferences.moveServer(folder, newPath);
        _sessions.remove(folder);
        moved++;
      } catch (error) {
        failures.add(describeError(error));
      }
    }
    await loadStoredServers();
    if (failures.isEmpty) {
      return ActionSuccess('Moved $moved server${moved == 1 ? '' : 's'} to the new folder.');
    }
    return ActionFailure('Moved $moved of ${folders.length} servers. ${failures.first}');
  }

  // This reservation covers file I/O across awaits, independently of JVM phase.
  final Set<String> _worldOperations = <String>{};

  @override
  Future<ActionResult> withWorldOperation(
    BifrostServer server,
    Future<ActionResult> Function() operation,
  ) async {
    if (serverByPath(server.path) == null) {
      return const ActionFailure('This server is no longer available.');
    }
    if (!_worldOperations.add(server.path)) {
      return const ActionFailure('Wait for the current world operation to finish.');
    }
    try {
      return await operation();
    } catch (error) {
      return ActionFailure(describeError(error));
    } finally {
      _worldOperations.remove(server.path);
    }
  }

  // Check the JVM as well as the UI phase in case a stop failed or the
  // foreground service is still being reattached.
  @override
  Future<void> requireWorldIdle(BifrostServer server) async {
    final status = await _runtime.getServerStatus();
    if (status.activeServerPath?.isNotEmpty == true && status.activeServerPath != server.path) {
      return;
    }
    if (!_hasExited(status)) {
      throw const LocalRuntimeServiceException('Stop the server before changing its world.');
    }
  }

  static bool _hasExited(LocalServerStatus status) =>
      const {'idle', 'stopped', 'error'}.contains(status.state);

  /// Deletes the server folder and its saved settings. Only allowed while
  /// the server is fully stopped ([ServerPhase.canChangeFiles]); deleting
  /// the files of a running server would crash it and lose the world.
  Future<ActionResult> deleteServer(BifrostServer server) =>
      withWorldOperation(server, () => _deleteServer(server));

  Future<ActionResult> _deleteServer(BifrostServer server) async {
    if (!_latest(server).phase.canChangeFiles) {
      return _blocked(server, 'Stop ${server.name} before deleting it.');
    }
    try {
      if (server.path.trim().isNotEmpty) {
        await requireWorldIdle(server);
        await _storage.deleteServerDirectory(server.path);
      }
      _sessions.remove(server.path);
      await _preferences.clearServer(server.path);
      ServerKeys.unregister(server.path);
      if (_lastStartedServerPath == server.path) {
        _lastStartedServerPath = null;
        if (Platform.isAndroid) {
          try {
            await _runtime.cancelNotification();
          } catch (e) {
            debugPrint('Failed to cancel Android notification on server deletion: $e');
          }
        }
        await _preferences.clearLastStartedServerPath();
      }
      await loadStoredServers();
      return ActionSuccess('Deleted ${server.name}');
    } on ServerStorageException catch (error) {
      lastErrorMessage = error.message;
      notifyListeners();
      return ActionFailure(error.message);
    }
  }

  // ------------------------------------------------------------ lifecycle

  Future<void> testRuntime(BifrostServer server) async {
    if (server.path.trim().isEmpty) {
      return;
    }

    _updateServer(
      server.path,
      isTestingRuntime: true,
      consoleLabel: 'Testing JVM',
      runtimeMessage:
          'Preparing bundled runtime and running java -version using the local JVM launch model.',
    );

    try {
      final int runtimeMajor = _runtimeMajorFor(server);
      final LocalRuntimeStatus preparedStatus = await _runtime
          .prepareBundledRuntimeHome(runtimeMajor: runtimeMajor);
      final LocalRuntimeTestResult testResult = await _runtime.runJavaVersion(
        workingDirectory: server.path,
        runtimeMajor: runtimeMajor,
      );

      final bool passed = testResult.exitCode == 0;
      _updateServer(
        server.path,
        isTestingRuntime: false,
        consoleLabel: passed ? 'Runtime OK' : 'Runtime Failed',
        runtimeMessage:
            'Local runtime test exit=${testResult.exitCode}. '
            'home=${testResult.status.runtimeHomeExists}, '
            'release=${testResult.status.releaseExists}, '
            'libjli=${testResult.status.libjliExists}, '
            'libjvm=${testResult.status.libjvmExists}, '
            'modules=${testResult.status.modulesExists}. '
            'Prepared Java $runtimeMajor home: ${preparedStatus.runtimeHome}.',
      );
    } on LocalRuntimeServiceException catch (error) {
      _updateServer(
        server.path,
        isTestingRuntime: false,
        consoleLabel: 'Runtime Error',
        runtimeMessage: error.message,
      );
    } catch (_) {
      _updateServer(
        server.path,
        isTestingRuntime: false,
        consoleLabel: 'Runtime Error',
        runtimeMessage: 'Unable to complete the local runtime test.',
      );
    }
  }

  /// The other server whose JVM may be up, if any. The native runtime runs
  /// one server at a time.
  BifrostServer? _otherActiveServer(String serverPath) {
    return _servers
        .where((BifrostServer s) => s.path != serverPath && s.phase.isActive)
        .firstOrNull;
  }

  /// The freshest copy of [server] (callers may hold an old one).
  BifrostServer _latest(BifrostServer server) => serverByPath(server.path) ?? server;

  /// Rejects an action that [ServerPhase] doesn't allow right now, with a
  /// message that is also shown on the server.
  ActionFailure _blocked(BifrostServer server, String message) {
    _updateServer(server.path, runtimeMessage: message);
    _logActivity(server.path, message);
    return ActionFailure(message);
  }

  /// Starts the server. Allowed from offline, stopped or error
  /// ([ServerPhase.canStart]); `restartServer` also uses it mid-restart.
  Future<ActionResult> startServer(
    BifrostServer server, {
    bool partOfRestart = false,
  }) async {
    if (server.path.trim().isEmpty) {
      return const ActionFailure('This server has no folder.');
    }
    if (serverByPath(server.path) == null || _worldOperations.contains(server.path)) {
      return const ActionFailure('Server unavailable or a world operation is in progress.');
    }
    final ServerPhase phase = _latest(server).phase;
    if (!phase.canStart && !(partOfRestart && phase == ServerPhase.restarting)) {
      return _blocked(server, switch (phase) {
        ServerPhase.running => '${server.name} is already running.',
        ServerPhase.starting => '${server.name} is already starting.',
        _ => 'Wait until ${server.name} has stopped, then start it again.',
      });
    }

    final BifrostServer? running = _otherActiveServer(server.path);
    if (running != null) {
      return _blocked(
        server,
        'Stop ${running.name} first. Bifrost runs one server at a time.',
      );
    }

    _session(server.path).resetForLaunch();
    _lastStartedServerPath = server.path;

    _updateServer(
      server.path,
      phase: ServerPhase.starting,
      runtimeMessage:
          'Preparing eula.txt, resolving the downloaded jar, and launching the local JVM.',
    );

    try {
      await _preferences.saveLastStartedServerPath(server.path);
      _updateNativeNotification(server);
      final ServerLaunchConfig launchConfig = await _storage.prepareServerLaunch(
        serverPath: server.path,
        memoryLabel: server.memoryLabel,
      );

      final int runtimeMajor = _runtimeMajorFor(server);
      if (_latest(server).phase != ServerPhase.starting) {
        return const ActionFailure('Server start was cancelled.');
      }
      final LocalServerStatus status = await _runtime.startServer(
        serverPath: launchConfig.serverDirectory.path,
        jarPath: launchConfig.jarFilePath,
        maxRamMb: launchConfig.maxRamMb,
        runtimeMajor: runtimeMajor,
      );

      _applyServerStatus(
        serverPath: server.path,
        status: status,
        fallbackMessage:
            'Launching ${launchConfig.jarFilePath} with Java $runtimeMajor and ${launchConfig.maxRamMb} MB.',
      );
      _startMonitoring(server.path);
      return ActionSuccess('Starting ${server.name}…');
    } on ServerStorageException catch (error) {
      return _markFailed(server.path, 'Launch Failed', error.message);
    } on LocalRuntimeServiceException catch (error) {
      return _markFailed(server.path, 'Launch Failed', error.message);
    } catch (_) {
      return _markFailed(server.path, 'Launch Failed', 'Unable to start the local server runtime.');
    }
  }

  /// Asks the server to stop. Allowed while starting or running, and after
  /// an error (the process may still be alive). See [ServerPhase.canStop].
  @override
  Future<ActionResult> stopServer(BifrostServer server) async {
    if (server.path.trim().isEmpty) {
      return const ActionFailure('This server has no folder.');
    }
    final ServerPhase phase = _latest(server).phase;
    if (_worldOperations.contains(server.path) && syncActivity == SyncActivity.uploading) {
      return const ActionFailure('Wait for the backup to finish before stopping.');
    }
    if (!phase.canStop && phase != ServerPhase.error) {
      return _blocked(server, switch (phase) {
        ServerPhase.stopping || ServerPhase.restarting =>
          '${server.name} is already stopping.',
        _ => '${server.name} is not running.',
      });
    }

    _session(server.path).onlinePlayers.clear();
    _updateServer(
      server.path,
      phase: ServerPhase.stopping,
      runtimeMessage: 'Sending graceful stop command to the local server JVM.',
    );

    try {
      final LocalServerStatus status = await _runtime.stopServer();
      _applyServerStatus(serverPath: server.path, status: status);
      _startMonitoring(server.path);
      return ActionSuccess('Stopping ${server.name}…');
    } on LocalRuntimeServiceException catch (error) {
      return _markFailed(server.path, 'Stop Failed', error.message);
    } catch (_) {
      return _markFailed(server.path, 'Stop Failed', 'Unable to stop the local server runtime.');
    }
  }

  /// Stops the running server, waits for the process to exit, and starts it
  /// again. Only allowed while running ([ServerPhase.canRestart]).
  Future<ActionResult> restartServer(BifrostServer server) async {
    if (server.path.trim().isEmpty) {
      return const ActionFailure('This server has no folder.');
    }
    final BifrostServer current = _latest(server);
    if (_worldOperations.contains(server.path)) {
      return const ActionFailure('Wait for the current world operation to finish.');
    }
    if (!current.phase.canRestart) {
      return _blocked(server, '${server.name} can only be restarted while it is running.');
    }

    _updateServer(
      server.path,
      phase: ServerPhase.restarting,
      runtimeMessage: 'Stopping the server before launching it again.',
    );

    try {
      await _runtime.stopServer();
      await _waitForServerIdle();
      return await startServer(_latest(server), partOfRestart: true);
    } on LocalRuntimeServiceException catch (error) {
      return _markFailed(server.path, 'Restart Failed', error.message);
    } on ServerStorageException catch (error) {
      return _markFailed(server.path, 'Restart Failed', error.message);
    } catch (_) {
      return _markFailed(server.path, 'Restart Failed', 'Unable to restart the server.');
    }
  }

  ActionFailure _markFailed(String serverPath, String consoleLabel, String message) {
    _updateServer(
      serverPath,
      phase: ServerPhase.error,
      consoleLabel: consoleLabel,
      runtimeMessage: message,
    );
    _logActivity(serverPath, '$consoleLabel: $message', isError: true);
    return ActionFailure(message);
  }

  int _runtimeMajorFor(BifrostServer server) {
    return JavaRuntimeResolver.runtimeMajorFor(
      serverType: server.type,
      minecraftVersion: server.version,
    );
  }

  Future<void> _waitForServerIdle() async {
    for (var attempt = 0; attempt < 45; attempt++) {
      final LocalServerStatus status = await _runtime.getServerStatus();
      if (_hasExited(status)) {
        return;
      }
      if (status.state == 'running') {
        throw const LocalRuntimeServiceException('Server is still running.');
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }

    throw const LocalRuntimeServiceException(
      'Timed out waiting for the server to stop.',
    );
  }

  Future<void> _withLastStartedServer(
    Future<void> Function(BifrostServer server) action,
  ) async {
    final String? path = _lastStartedServerPath;
    final BifrostServer? server = path == null ? null : serverByPath(path);
    if (server != null) {
      await action(server);
    }
  }

  // ------------------------------------------------------------ monitoring
  //
  // One timer for the whole app. It runs while a JVM is active (starting,
  // running or stopping) and stops itself afterwards. Every tick fetches new
  // console output; every other tick also refreshes status, memory and
  // playtime. Pages just listen for changes.

  /// Whether the background monitor is currently running.
  @visibleForTesting
  bool get isMonitoring => _monitor.isActive;

  /// The monitor itself, for tests that feed it events.
  @visibleForTesting
  ServerMonitor get monitor => _monitor;

  void _startMonitoring(String serverPath) => _monitor.start(serverPath);

  void _stopMonitoring() => _monitor.stop();

  /// One poll step. Public only so tests can drive it without timers.
  @visibleForTesting
  Future<void> monitorTick() => _monitor.tick();

  // ServerMonitorHost -----------------------------------------------------

  @override
  String? resolveActiveServerPath(String? reportedPath, String? monitoredPath) {
    if (reportedPath != null && serverByPath(reportedPath) != null) {
      return reportedPath;
    }
    return monitoredPath;
  }

  @override
  Future<void> applyMonitoredStatus(
    String serverPath,
    LocalServerStatus status,
    Duration elapsed,
  ) async {
    _applyServerStatus(serverPath: serverPath, status: status);
    await _accruePlaytime(serverPath, status, elapsed);
  }

  @override
  void applyConsoleOutput(String serverPath, LocalConsoleOutput console) {
    final ServerSession session = _session(serverPath);
    final int lastOffset = session.consoleOffset;
    final bool reset = console.reset || console.totalWritten < lastOffset;
    if (reset) {
      session.replaceConsole(console.output);
    } else {
      session.appendConsole(console.output);
    }
    session.consoleOffset = console.totalWritten;
    if (console.output.isNotEmpty) {
      _ingestConsole(serverPath, console.output);
    }
    if (reset || console.output.isNotEmpty) {
      notifyListeners();
    }
  }

  @override
  Future<void> pollConsole(String serverPath) => fetchConsoleDeltasFor(serverPath);

  @override
  int consoleOffsetFor(String serverPath) => _session(serverPath).consoleOffset;

  // DriveSyncHost ---------------------------------------------------------

  @override
  BifrostServer latestServer(BifrostServer server) => _latest(server);

  @override
  Future<void> confirmSaveCommand(BifrostServer server, String command) async {
    final status = await _runtime.getServerStatus();
    if (status.state != 'running' || status.activeServerPath != server.path) {
      throw const LocalRuntimeServiceException('The selected server is no longer online.');
    }
    final offset = (await _runtime.getServerConsoleOutput(0)).totalWritten;
    final result = await sendServerCommand(
      server: server,
      command: command,
      recordInHistory: false,
    );
    if (result.isFailure) throw LocalRuntimeServiceException(result.message);
    final expected = switch (command) {
      'save-all flush' => r'(?:Saved the (?:game|world)|Save complete|Flushing complete)',
      'save-off' => r'(?:Automatic saving is now disabled|Turned off world auto-saving|Saving is already turned off)',
      'save-on' => r'(?:Automatic saving is now enabled|Turned on world auto-saving|Saving is already turned on)',
      _ => throw ArgumentError.value(command),
    };
    final confirmation = RegExp(
      r'(?:^|\]:\s*)' + expected + r'[.!]?\s*$',
      multiLine: true, caseSensitive: false,
    );
    for (var i = 0; i < 120; i++) {
      final delta = await _runtime.getServerConsoleOutput(offset);
      if (!delta.reset && confirmation.hasMatch(delta.output)) return;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw LocalRuntimeServiceException('Server did not confirm $command.');
  }

  @override
  Future<void> waitForServerIdle() => _waitForServerIdle();

  @override
  void recordSyncTime(String serverPath, DateTime when) {
    _session(serverPath).lastSyncTime = when;
  }

  @override
  void logActivity(String serverPath, String message, {bool isError = false}) =>
      _logActivity(serverPath, message, isError: isError);

  Future<void> _accruePlaytime(
    String serverPath,
    LocalServerStatus status,
    Duration elapsed,
  ) async {
    final ServerSession session = _session(serverPath);
    if (status.state != 'running' || session.onlinePlayers.isEmpty) {
      return;
    }
    session.playtimeSeconds += elapsed.inSeconds;
    notifyListeners();

    if (session.playtimeSeconds < autoSyncPlaytimeSeconds) {
      return;
    }
    session.playtimeSeconds = 0;
    final bool autoSyncEnabled = await _preferences.isAutoSyncEnabled(serverPath);
    final BifrostServer? server = serverByPath(serverPath);
    if (autoSyncEnabled && server != null && _drive.currentUser != null) {
      _logActivity(serverPath, 'Auto-sync started after 5 minutes of play.');
      unawaited(syncWorldToGoogleDrive(server));
    }
  }

  Future<void> _reattachToActiveServer() async {
    try {
      final LocalServerStatus status = await _runtime.getServerStatus();
      final String? path = status.activeServerPath;
      if (path == null || serverByPath(path) == null) {
        return;
      }
      _applyServerStatus(serverPath: path, status: status);
      if (ServerPhase.fromNative(status.state).isActive) {
        _startMonitoring(path);
      }
    } catch (_) {
      // No native runtime available (e.g. tests, unsupported platform).
    }
  }

  /// Fetches status once and resumes monitoring if the server is active.
  /// Pages call this when opened so they show fresh data immediately.
  Future<void> refreshServerStatusFor(String serverPath) async {
    try {
      final LocalServerStatus status = await _runtime.getServerStatus();
      final String activeServerPath = status.activeServerPath ?? serverPath;
      _applyServerStatus(serverPath: activeServerPath, status: status);

      if (ServerStateLabels.hasConsole(status.state)) {
        await fetchConsoleDeltasFor(activeServerPath);
      }
      if (ServerPhase.fromNative(status.state).isActive) {
        _startMonitoring(activeServerPath);
      }
    } catch (_) {
      // A dashboard/terminal refresh should not surface transient channel errors.
    }
  }

  /// Pulls console output written since the last read and appends it.
  /// Returns the new output (empty if nothing new or a fetch is in flight).
  Future<String> fetchConsoleDeltasFor(String serverPath) async {
    final ServerSession session = _session(serverPath);
    if (session.consoleFetchInFlight) {
      return '';
    }
    session.consoleFetchInFlight = true;
    try {
      final LocalConsoleOutput result = await _runtime.getServerConsoleOutput(
        session.consoleOffset,
      );
      applyConsoleOutput(serverPath, result);
      return result.output;
    } catch (_) {
      // Ignore channel errors during background sync.
      return '';
    } finally {
      session.consoleFetchInFlight = false;
    }
  }

  void _applyServerStatus({
    required String serverPath,
    required LocalServerStatus status,
    String? fallbackMessage,
  }) {
    final ServerSession session = _session(serverPath);
    session.memoryUsageMb = status.memoryUsageMb;
    if (status.consoleOutput.trim().isNotEmpty) {
      session.replaceConsole(status.consoleOutput);
      _ingestConsole(serverPath, status.consoleOutput);
    }
    _updateServer(
      serverPath,
      phase: ServerPhase.fromNative(status.state),
      runtimeMessage: status.lastMessage ?? fallbackMessage,
      fromNative: true,
    );
  }

  /// Updates online and known players from console text and persists new names.
  void _ingestConsole(String serverPath, String output) {
    final ConsoleScan scan = ConsoleParser.scan(output);
    if (scan.isEmpty) {
      return;
    }
    final ServerSession session = _session(serverPath);
    final bool onlineChanged = session.applyPresence(scan.presenceEvents);
    final bool knownChanged = session.rememberPlayers(scan.mentionedPlayers);

    scan.playerUuids.forEach((String player, String uuid) {
      unawaited(_preferences.savePlayerUuid(serverPath, player, uuid));
    });
    if (knownChanged) {
      unawaited(_preferences.mergeKnownPlayers(serverPath, session.knownPlayers));
    }
    if (onlineChanged || knownChanged) {
      notifyListeners();
    }
  }

  /// The only place a server's [ServerPhase] changes.
  ///
  /// [fromNative] marks a state reported by the runtime: it is applied as a
  /// fact unless the current phase declines it
  /// ([ServerPhase.acceptsNativeReport]). Transitions missing from
  /// [ServerPhase.allowedNext] are still applied (the runtime is the
  /// authority) but logged in debug builds, because they point to a bug.
  void _updateServer(
    String serverPath, {
    ServerPhase? phase,
    String? consoleLabel,
    String? runtimeMessage,
    bool? isTestingRuntime,
    bool fromNative = false,
  }) {
    final int index = _servers.indexWhere(
      (BifrostServer server) => server.path == serverPath,
    );
    if (index == -1) {
      return;
    }

    final BifrostServer current = _servers[index];
    ServerPhase? next = phase;
    if (next != null && next != current.phase) {
      if (fromNative && !current.phase.acceptsNativeReport(next)) {
        next = null;
      } else if (!current.phase.canTransitionTo(next)) {
        debugPrint(
          'ServerPhase: unexpected ${current.phase.name} -> ${next.name} '
          'for $serverPath${fromNative ? ' (reported by runtime)' : ''}',
        );
      }
    }

    _servers[index] = current.copyWith(
      phase: next,
      consoleLabel: consoleLabel,
      runtimeMessage: runtimeMessage,
      isTestingRuntime: isTestingRuntime,
    );
    if (_lastStartedServerPath == serverPath) {
      _updateNativeNotification(_servers[index]);
    }
    notifyListeners();

    if (next != null && next != current.phase) {
      _logActivity(
        serverPath,
        'Status: ${next.label}',
        isError: next == ServerPhase.error,
      );
      unawaited(
        _events
            .onStatusChanged(_servers[index], current.phase, next)
            .then((String? error) => _logIfFailed(serverPath, error)),
      );
    }
  }

  void _updateNativeNotification(BifrostServer server) {
    if (Platform.isAndroid) {
      _runtime.updateNotification(
        name: server.name,
        type: server.type,
        version: server.version,
        status: server.status,
      );
    }
  }

  // -------------------------------------------------------------- console

  /// Sends [command] to the running server's console. Commands typed by the
  /// user are kept in the terminal history; pass [recordInHistory] false for
  /// commands Bifrost sends itself.
  Future<ActionResult> sendServerCommand({
    required BifrostServer server,
    required String command,
    bool recordInHistory = true,
  }) async {
    final String trimmedCommand = command.trim();
    if (trimmedCommand.isEmpty) {
      return const ActionFailure('Type a command first.');
    }

    try {
      final LocalServerStatus status = await _runtime.sendServerCommand(
        trimmedCommand,
      );
      if (recordInHistory) {
        _session(server.path).rememberCommand(trimmedCommand);
      }
      _applyServerStatus(serverPath: server.path, status: status);
      return ActionSuccess('Sent: $trimmedCommand');
    } on LocalRuntimeServiceException catch (error) {
      _updateServer(server.path, runtimeMessage: error.message);
      return ActionFailure(error.message);
    }
  }

  // ------------------------------------------------- files, worlds, config

  Future<Map<String, String>> readServerProperties(BifrostServer server) {
    return _storage.readServerProperties(server.path);
  }

  @override
  Future<String> resolveWorldDirectoryPath(BifrostServer server) {
    return _storage.resolveWorldDirectoryPath(server.path);
  }

  Future<ActionResult> exportWorldBackup(BifrostServer server) =>
      withWorldOperation(server, () async {
        if (!_latest(server).phase.canChangeFiles) {
          return const ActionFailure('Stop the server before copying its world.');
        }
        await requireWorldIdle(server);
        return _exportWorldBackup(server);
      });

  Future<ActionResult> _exportWorldBackup(BifrostServer server) async {
    try {
      final String destination = await _storage.exportWorldBackup(server.path);
      return ActionSuccess('World exported to $destination');
    } on ServerStorageException catch (error) {
      _updateServer(server.path, runtimeMessage: error.message);
      return ActionFailure(error.message);
    }
  }

  Future<ActionResult> importWorldFromDirectory({
    required BifrostServer server,
    required String sourcePath,
  }) => withWorldOperation(server, () async {
    if (!_latest(server).phase.canChangeFiles) {
      return const ActionFailure('Stop the server before uploading a world.');
    }
    try {
      await requireWorldIdle(server);
      final String? backup = await _storage.importWorldFromDirectory(
        serverPath: server.path,
        sourcePath: sourcePath,
      );
      return ActionSuccess('World uploaded from $sourcePath.${DriveSyncCoordinator.backupNote(backup)}');
    } on ServerStorageException catch (error) {
      _updateServer(server.path, runtimeMessage: error.message);
      return ActionFailure(error.message);
    }
  });

  Future<ActionResult> regenerateWorld(BifrostServer server) =>
      withWorldOperation(server, () async {
    if (!_latest(server).phase.canChangeFiles) {
      return const ActionFailure('Stop the server before regenerating the world.');
    }
    try {
      await requireWorldIdle(server);
      final ({String seed, String? backupPath}) result =
          await _storage.regenerateWorldWithRandomSeed(server.path);
      return ActionSuccess(
        'New world will generate with seed ${result.seed} on next start.'
        '${DriveSyncCoordinator.backupNote(result.backupPath)}',
      );
    } on ServerStorageException catch (error) {
      _updateServer(server.path, runtimeMessage: error.message);
      return ActionFailure(error.message);
    }
  });

  Future<bool> isEulaAccepted(BifrostServer server) async {
    try {
      return await _storage.isEulaAccepted(server.path);
    } catch (_) {
      return false;
    }
  }

  Future<ActionResult> acceptEula(BifrostServer server) async {
    try {
      await _storage.acceptEula(server.path);
      return const ActionSuccess('EULA accepted.');
    } on ServerStorageException catch (error) {
      _updateServer(server.path, runtimeMessage: error.message);
      return ActionFailure(error.message);
    }
  }

  Future<ActionResult> updateServerProperty({
    required BifrostServer server,
    required String key,
    required String value,
  }) {
    return _writeProperty(
      server,
      key,
      value,
      'Updated $key=$value. Restart the server to apply it.',
    );
  }

  Future<ActionResult> updateOnlineMode({
    required BifrostServer server,
    required bool enabled,
  }) {
    return _writeProperty(
      server,
      'online-mode',
      enabled ? 'true' : 'false',
      enabled
          ? 'Online authentication enabled. Restart the server to apply it.'
          : 'Online authentication disabled. Restart the server to apply it.',
    );
  }

  Future<ActionResult> _writeProperty(
    BifrostServer server,
    String key,
    String value,
    String successMessage,
  ) async {
    try {
      await _storage.updateServerProperty(
        serverPath: server.path,
        key: key,
        value: value,
      );
      _updateServer(server.path, runtimeMessage: successMessage);
      return ActionSuccess(successMessage);
    } on ServerStorageException catch (error) {
      _updateServer(server.path, runtimeMessage: error.message);
      return ActionFailure(error.message);
    }
  }

  // --------------------------------------------------------------- players

  Future<Map<String, List<String>>> readPlayerAccessLists(BifrostServer server) {
    return _storage.readPlayerAccessLists(server.path);
  }

  /// Adds a player or IP to whitelist/ops/bans by editing the JSON file.
  /// Only valid while the server is fully stopped; while it runs, send the
  /// matching console command instead.
  ///
  /// Name-based entries get a real UUID (known from this server's history,
  /// looked up from Mojang in online mode, or computed in offline mode),
  /// because Minecraft ignores entries without one.
  ///
  /// Throws [ServerStorageException] or [PlayerUuidException] with a
  /// user-facing message.
  Future<void> addPlayerAccessEntryOffline({
    required BifrostServer server,
    required String storageKey,
    required String value,
  }) async {
    _requireStopped(server);
    String entryValue = value.trim();
    String? uuid;
    if (storageKey != 'bannedIps') {
      final ResolvedPlayer player = await _resolvePlayer(server, entryValue);
      entryValue = player.name;
      uuid = player.uuid;
    }
    await _storage.addPlayerAccessEntryOffline(
      serverPath: server.path,
      storageKey: storageKey,
      value: entryValue,
      uuid: uuid,
    );
    notifyListeners();
  }

  void _requireStopped(BifrostServer server) {
    if (!_latest(server).phase.canChangeFiles) {
      throw const ServerStorageException(
        'Wait until the server has fully stopped, or use the command while it is running.',
      );
    }
  }

  Future<ResolvedPlayer> _resolvePlayer(BifrostServer server, String name) async {
    // A UUID this server has already seen wins: it is what the server uses.
    for (final PlayerRecord record in await readPlayerRecords(server)) {
      final String? recordUuid = record.uuid?.trim();
      if (record.name?.trim().toLowerCase() == name.toLowerCase() &&
          recordUuid != null &&
          recordUuid.isNotEmpty) {
        return ResolvedPlayer(
          name: record.name!.trim(),
          uuid: PlayerUuidResolver.formatUuid(recordUuid),
        );
      }
    }
    final Map<String, String> properties = await _storage.readServerProperties(
      server.path,
    );
    final bool onlineMode = properties['online-mode']?.toLowerCase() != 'false';
    return _uuidResolver.resolve(name, onlineMode: onlineMode);
  }

  Future<void> removePlayerAccessEntryOffline({
    required BifrostServer server,
    required String storageKey,
    required String value,
  }) async {
    _requireStopped(server);
    await _storage.removePlayerAccessEntryOffline(
      serverPath: server.path,
      storageKey: storageKey,
      value: value,
    );
    notifyListeners();
  }

  Future<List<String>> readPlayedPlayers(BifrostServer server) async {
    return ServerSession.sortedCaseInsensitive(<String>{
      ...await _storage.readPlayedPlayers(server.path),
      ...await _preferences.loadKnownPlayers(server.path),
    });
  }

  /// Merges players from the server's files, persisted history and the live
  /// console into one list, de-duplicated by UUID or name.
  Future<List<PlayerRecord>> readPlayerRecords(BifrostServer server) async {
    final Map<String, PlayerRecord> records = <String, PlayerRecord>{};

    void addRecord(PlayerRecord record) {
      if (!record.hasName && !record.hasUuid) {
        return;
      }
      final String key = record.normalizedKey;
      final PlayerRecord? existing = records[key];
      records[key] = existing == null ? record : existing.merge(record);
    }

    for (final PlayerRecord record in await _storage.readPlayerRecords(server.path)) {
      addRecord(record);
    }

    for (final String player in await _preferences.loadKnownPlayers(server.path)) {
      final String? uuid = await _preferences.loadPlayerUuid(server.path, player);
      addRecord(PlayerRecord(name: player, uuid: uuid, source: 'persisted'));
    }

    for (final String player in knownPlayersFor(server.path)) {
      final String? uuid = await _preferences.loadPlayerUuid(server.path, player);
      addRecord(PlayerRecord(name: player, uuid: uuid, source: 'console'));
    }

    return records.values.toList()
      ..sort(
        (PlayerRecord a, PlayerRecord b) =>
            a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
      );
  }

  // ---------------------------------------------------------- Google Drive

  Future<ActionResult> syncWorldToGoogleDrive(BifrostServer server) =>
      driveSync.upload(server);

  Future<ActionResult> downloadAndSyncWorldFromGoogleDrive(
    BifrostServer server,
    String fileId,
  ) =>
      driveSync.download(server, fileId);

  Future<ActionResult> createAndSyncServerFromSharedFile({
    required String name,
    required String version,
    required String type,
    required String memoryLabel,
    required String fileId,
  }) async {
    final String uniqueName = generateUniqueServerName(name);
    final ActionResult createResult = await createServer(
      AddServerResult(
        name: uniqueName,
        version: version,
        serverType: type,
        memoryLabel: memoryLabel,
      ),
    );
    if (createResult is ActionFailure) {
      return createResult;
    }

    final BifrostServer? newServer = _servers
        .where((BifrostServer s) => s.name == uniqueName)
        .firstOrNull;
    if (newServer == null) {
      return const ActionFailure('Failed to locate the newly created server.');
    }
    return downloadAndSyncWorldFromGoogleDrive(newServer, fileId);
  }

  // ------------------------------------------------------------ housekeeping

  @visibleForTesting
  void resetForTesting() {
    _monitor.reset();
    _servers.clear();
    _sessions.clear();
    isLoadingServers = true;
    loadErrorMessage = null;
    _lastStartedServerPath = null;
    _creator.reset();
    lastErrorMessage = null;
  }

  @override
  void dispose() {
    _stopMonitoring();
    super.dispose();
  }
}
