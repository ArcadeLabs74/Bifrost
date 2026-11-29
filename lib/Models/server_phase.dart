/// The lifecycle of one Minecraft server, as an explicit state machine.
///
/// This is the single source of truth for "what is this server doing" and
/// "what is the user allowed to do with it right now". Before it existed the
/// same information was spread over status strings (`'Running'`), a separate
/// `isBusy` flag and native state strings, and nothing stopped impossible
/// actions such as deleting a running server's folder.
///
/// ```text
///            start                 native: running
///  offline ─────────▶ starting ───────────────────▶ running
///  stopped ─────────▶    │  ▲                          │ │
///  error   ─────────▶    │  └──────── restart ─────────┘ │ stop
///                        │         (via restarting)      ▼
///                        └──────── stop ──────────▶ stopping ──▶ stopped
///        any active phase ── crash / failure ──▶ error
/// ```
///
/// Rules (enforced by `ServerManagerService`, tested in
/// `test/unit/server_phase_test.dart`):
/// * **User actions** are only allowed when the guard says so
///   ([canStart], [canStop], [canRestart], [canChangeFiles]).
/// * **Native reports** are facts and are applied, except that a
///   [restarting] server ignores "starting"/"running" reports that arrive
///   before the old process has stopped (they would make the UI flicker).
/// * Every transition must be listed in [allowedNext]; anything else is
///   logged in debug builds as a bug.
///
/// See `docs/STATE_MACHINES.md`.
enum ServerPhase {
  /// No JVM. Never started in this app session, or the runtime is idle.
  offline('Offline', 'Ready'),

  /// JVM launched, world loading.
  starting('Starting', 'Bootstrapping'),

  /// Accepting players.
  running('Running', 'Live'),

  /// A stop was requested; the server is saving and shutting down.
  stopping('Stopping', 'Stopping'),

  /// Stopping the old process before starting it again.
  restarting('Restarting', 'Restarting'),

  /// Shut down cleanly.
  stopped('Stopped', 'Stopped'),

  /// Crashed, or an action (launch, stop, restart) failed.
  error('Error', 'Crashed');

  const ServerPhase(this.label, this.consoleLabel);

  /// Text shown in status chips. Also the value of `BifrostServer.status`.
  final String label;

  /// Default text for the console badge in this phase.
  final String consoleLabel;

  // ------------------------------------------------------------ queries

  /// Accepting players.
  bool get isOnline => this == running;

  /// Moving between stable phases; most actions must wait.
  bool get isTransitioning =>
      this == starting || this == stopping || this == restarting;

  /// A JVM process may exist, so its files are in use.
  bool get isActive => isOnline || isTransitioning;

  // ------------------------------------------------------------- guards

  bool get canStart => this == offline || this == stopped || this == error;

  bool get canStop => this == starting || this == running;

  bool get canRestart => this == running;

  /// Deleting the server, replacing or regenerating its world, and editing
  /// player list files directly all need the server fully stopped.
  bool get canChangeFiles => !isActive;

  // -------------------------------------------------------- transitions

  /// Phases this phase may move to.
  Set<ServerPhase> get allowedNext => switch (this) {
        offline => const <ServerPhase>{starting, running, stopping, stopped, error},
        stopped => const <ServerPhase>{starting, offline, error},
        error => const <ServerPhase>{starting, offline, stopped, running},
        starting => const <ServerPhase>{running, stopping, stopped, offline, error},
        running => const <ServerPhase>{stopping, restarting, stopped, offline, error},
        stopping => const <ServerPhase>{stopped, offline, error, running},
        restarting => const <ServerPhase>{starting, stopping, stopped, offline, error},
      };

  bool canTransitionTo(ServerPhase next) =>
      next == this || allowedNext.contains(next);

  /// Whether a state reported by the native runtime should be applied while
  /// in this phase. See the class rules.
  bool acceptsNativeReport(ServerPhase reported) {
    if (this == restarting && (reported == running || reported == starting)) {
      return false;
    }
    return true;
  }

  // ----------------------------------------------------------- mapping

  /// Maps the native runtime's state (`LocalRuntimeManager.kt`):
  /// `idle`, `starting`, `running`, `stopping`, `stopped`, `error`.
  static ServerPhase fromNative(String state) => switch (state) {
        'starting' => starting,
        'running' => running,
        'stopping' => stopping,
        'stopped' => stopped,
        'error' => error,
        _ => offline,
      };

  /// Maps a status label (`'Running'`) back to a phase, for data stored by
  /// older versions. Unknown labels are [offline].
  static ServerPhase fromLabel(String? label) {
    for (final ServerPhase phase in values) {
      if (phase.label == label) {
        return phase;
      }
    }
    return offline;
  }
}

/// Steps of creating a server, shown on the download card.
enum ServerCreationStage {
  idle(''),
  preparing('Creating server folder…'),
  resolving('Finding the server download…'),
  downloading('Downloading…'),
  finishing('Finishing up…');

  const ServerCreationStage(this.label);

  /// User-facing description of the step.
  final String label;

  bool get isActive => this != idle;
}

/// What the Google Drive sync is doing. Only one sync runs at a time.
enum SyncActivity {
  idle,

  /// Uploading this device's world to Drive.
  uploading,

  /// Downloading a world from Drive into a server.
  downloading;

  bool get isActive => this != idle;
}
