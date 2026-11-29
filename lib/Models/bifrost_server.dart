import 'package:bifrost/Models/server_phase.dart';

/// A server as the UI sees it. Immutable; `ServerManagerService` replaces it
/// with [copyWith] when something changes.
class BifrostServer {
  const BifrostServer({
    required this.name,
    required this.version,
    required this.type,
    required this.memoryLabel,
    required this.path,
    String? id,
    this.phase = ServerPhase.offline,
    String? consoleLabel,
    this.runtimeMessage,
    this.isTestingRuntime = false,
  }) : _consoleLabel = consoleLabel,
       id = id ?? path;

  final String name;
  final String version;
  final String type;
  final String memoryLabel;
  final String path;

  /// Stable id from `bifrost_server.json`; survives folder renames and moves.
  /// Falls back to [path] for servers that have none yet.
  final String id;

  /// Where the server is in its lifecycle. See [ServerPhase].
  final ServerPhase phase;

  final String? _consoleLabel;
  final String? runtimeMessage;

  /// A `java -version` check is running (the "Test runtime" action).
  final bool isTestingRuntime;

  /// Status label, e.g. `'Running'`. Derived from [phase].
  String get status => phase.label;

  /// Console badge text: a specific label set by an action (such as
  /// `'Runtime OK'`), or the phase's default.
  String get consoleLabel => _consoleLabel ?? phase.consoleLabel;

  bool get isOnline => phase.isOnline;

  /// Something is in progress, so start/stop buttons should wait.
  bool get isBusy => phase.isTransitioning || isTestingRuntime;

  factory BifrostServer.fromStorageMap(Map<String, Object> map) {
    return BifrostServer(
      name: map['name'] as String? ?? 'Unknown',
      version: map['version'] as String? ?? 'Unknown',
      type: map['type'] as String? ?? 'Unknown',
      memoryLabel: map['memory'] as String? ?? '2.0 GB',
      path: map['path'] as String? ?? '',
      id: map['id'] as String?,
      phase: ServerPhase.fromLabel(map['status'] as String?),
    );
  }

  /// Returns a copy with the given fields replaced.
  ///
  /// Changing [phase] resets the console badge to the new phase's default
  /// unless [consoleLabel] is given too.
  BifrostServer copyWith({
    String? name,
    String? version,
    String? type,
    String? memoryLabel,
    String? path,
    ServerPhase? phase,
    String? consoleLabel,
    String? runtimeMessage,
    bool? isTestingRuntime,
  }) {
    final bool phaseChanged = phase != null && phase != this.phase;
    return BifrostServer(
      name: name ?? this.name,
      version: version ?? this.version,
      type: type ?? this.type,
      memoryLabel: memoryLabel ?? this.memoryLabel,
      path: path ?? this.path,
      id: id,
      phase: phase ?? this.phase,
      consoleLabel: consoleLabel ?? (phaseChanged ? null : _consoleLabel),
      runtimeMessage: runtimeMessage ?? this.runtimeMessage,
      isTestingRuntime: isTestingRuntime ?? this.isTestingRuntime,
    );
  }
}
