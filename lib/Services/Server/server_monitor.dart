import 'dart:async';

import 'package:bifrost/Models/server_phase.dart';
import 'package:bifrost/Services/local_runtime_service.dart';
import 'package:bifrost/Utils/local_runtime_models.dart';
import 'package:flutter/foundation.dart';

/// How [ServerMonitor] gets updates from the native runtime.
enum MonitorMode {
  /// Listen to the native event stream (`bifrost/local_runtime/events`).
  /// Falls back to [poll] if the stream fails or isn't available.
  push,

  /// Ask for console output every interval and for status every second
  /// interval. Used when push isn't available.
  poll,

  /// No timer or stream: tests call [ServerMonitor.tick] or feed events.
  manual,
}

/// What the monitor needs from `ServerManagerService`.
abstract interface class ServerMonitorHost {
  /// The server a status report belongs to, or null if none is known.
  String? resolveActiveServerPath(String? reportedPath, String? monitoredPath);

  /// Applies a status report. [elapsed] is the time since the previous one,
  /// used for playtime.
  Future<void> applyMonitoredStatus(
    String serverPath,
    LocalServerStatus status,
    Duration elapsed,
  );

  /// Applies pushed console output.
  void applyConsoleOutput(String serverPath, LocalConsoleOutput console);

  /// Pulls console output since the last read (poll mode).
  Future<void> pollConsole(String serverPath);

  /// Console offset already read for [serverPath].
  int consoleOffsetFor(String serverPath);
}

/// Keeps the UI in sync with the JVM while a server is active.
///
/// Started when a server starts, stops or restarts, when a page refreshes an
/// active server, and when the app reattaches to a server the foreground
/// service kept running. Stops itself once the native state is no longer
/// starting, running or stopping, or after an error.
class ServerMonitor {
  ServerMonitor({
    required LocalRuntimeService runtime,
    required ServerMonitorHost host,
    this.mode = MonitorMode.push,
    this.interval = const Duration(seconds: 1),
  }) : _runtime = runtime,
       _host = host;

  final LocalRuntimeService _runtime;
  final ServerMonitorHost _host;

  /// The requested mode. [activeMode] can drop to [MonitorMode.poll] if the
  /// push stream fails.
  final MonitorMode mode;

  /// Poll interval (status is refreshed every second interval).
  final Duration interval;

  bool _active = false;
  String? _serverPath;
  MonitorMode _activeMode = MonitorMode.push;

  Timer? _timer;
  bool _tickInFlight = false;
  int _tickCount = 0;

  StreamSubscription<LocalRuntimeEvent>? _subscription;
  Future<void> _eventQueue = Future<void>.value();
  DateTime? _lastStatusAt;

  /// Longest gap counted as playtime between two status reports, so a long
  /// pause (app suspended) doesn't add a burst of playtime.
  static const Duration maxStatusGap = Duration(seconds: 5);

  bool get isActive => _active;

  /// How updates are arriving right now.
  MonitorMode get activeMode => _activeMode;

  String? get serverPath => _serverPath;

  /// Starts monitoring [serverPath], or switches an active monitor to it.
  void start(String serverPath) {
    _serverPath = serverPath;
    if (_active) {
      return;
    }
    _active = true;
    _tickCount = 0;
    _lastStatusAt = DateTime.now();
    _activeMode = mode;
    switch (mode) {
      case MonitorMode.push:
        _listen();
      case MonitorMode.poll:
        _startPolling();
      case MonitorMode.manual:
        break;
    }
  }

  void stop() {
    _active = false;
    _timer?.cancel();
    _timer = null;
    final StreamSubscription<LocalRuntimeEvent>? subscription = _subscription;
    _subscription = null;
    unawaited(subscription?.cancel());
  }

  /// Stops and forgets the server (tests, dispose).
  void reset() {
    stop();
    _serverPath = null;
  }

  // ------------------------------------------------------------------ push

  void _listen() {
    final String? path = _serverPath;
    if (path == null) {
      return;
    }
    _subscription = _runtime
        .serverEvents(lastTotalRead: _host.consoleOffsetFor(path))
        .listen(
          (LocalRuntimeEvent event) {
            _eventQueue = _eventQueue.then((_) => handleEvent(event));
          },
          onError: (Object error) {
            debugPrint('Runtime event stream unavailable, polling instead: $error');
            _fallBackToPolling();
          },
          onDone: () {
            if (_active && _activeMode == MonitorMode.push) {
              _fallBackToPolling();
            }
          },
          cancelOnError: true,
        );
  }

  void _fallBackToPolling() {
    _subscription = null;
    if (!_active) {
      return;
    }
    _activeMode = MonitorMode.poll;
    _startPolling();
  }

  /// Applies one pushed event. Public so tests can feed events directly.
  @visibleForTesting
  Future<void> handleEvent(LocalRuntimeEvent event) async {
    if (!_active) {
      return;
    }
    try {
      switch (event) {
        case LocalConsoleEvent(:final LocalConsoleOutput console):
          final String? path = _serverPath;
          if (path != null) {
            _host.applyConsoleOutput(path, console);
          }
        case LocalStatusEvent(:final LocalServerStatus status):
          final DateTime now = DateTime.now();
          final Duration gap = now.difference(_lastStatusAt ?? now);
          _lastStatusAt = now;
          await _applyStatus(status, gap > maxStatusGap ? maxStatusGap : gap);
      }
    } catch (error) {
      debugPrint('Server monitor stopped after an error: $error');
      stop();
    }
  }

  // ------------------------------------------------------------------ poll

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) => tick());
  }

  /// One poll step: console every tick, status every second tick. Tests
  /// call it directly in [MonitorMode.manual].
  Future<void> tick() async {
    if (_tickInFlight) {
      return;
    }
    _tickInFlight = true;
    final bool refreshStatus = _tickCount++ % 2 == 0;
    try {
      if (refreshStatus) {
        final LocalServerStatus status = await _runtime.getServerStatus();
        if (!await _applyStatus(status, interval * 2)) {
          return;
        }
      }
      final String? path = _serverPath;
      if (path != null) {
        await _host.pollConsole(path);
      }
    } catch (error) {
      debugPrint('Server monitor stopped after an error: $error');
      stop();
    } finally {
      _tickInFlight = false;
    }
  }

  // ---------------------------------------------------------------- shared

  /// Applies [status]; returns false (and stops) once the server is no
  /// longer active or no server can be matched.
  Future<bool> _applyStatus(LocalServerStatus status, Duration elapsed) async {
    final String? path = _host.resolveActiveServerPath(
      status.activeServerPath,
      _serverPath,
    );
    if (path == null) {
      stop();
      return false;
    }
    _serverPath = path;
    await _host.applyMonitoredStatus(path, status, elapsed);
    if (!ServerPhase.fromNative(status.state).isActive) {
      stop();
      return false;
    }
    return true;
  }
}
