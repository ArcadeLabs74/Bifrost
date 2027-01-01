import 'package:bifrost/models/server_activity.dart';
import 'package:bifrost/services/server/console_parser.dart';

/// In-memory runtime state for one server, keyed by its folder path in
/// `ServerManagerService`.
///
/// Before this class existed the same data lived in eight parallel
/// `Map<String, ...>` fields. Keeping it in one object means a server's state
/// can't get partly out of sync, and resetting it is one call.
class ServerSession {
  ServerSession();

  /// Last [ConsoleParser.maxConsoleLines] lines of console output.
  String consoleOutput = '';

  /// Total bytes the native side had written when we last read the console.
  int consoleOffset = 0;

  int _consoleGeneration = 0;
  int _consoleLineCount = 0;
  bool _consoleLineHasText = false;

  /// Counts lines independently of the capped scrollback buffer.
  ({int generation, int lines}) get consoleCursor =>
      (generation: _consoleGeneration, lines: _consoleLineCount);

  bool hasReportedWorldLoading = false;

  /// Guards against overlapping console fetches over the platform channel.
  bool consoleFetchInFlight = false;

  /// Players ever seen in this session's console (persisted separately).
  final Set<String> knownPlayers = <String>{};

  /// Players currently online, derived from join/leave lines.
  final Set<String> onlinePlayers = <String>{};

  int memoryUsageMb = 0;

  /// Seconds of play with at least one player online since the last
  /// auto-sync. Resets to 0 when it reaches the auto-sync threshold.
  int playtimeSeconds = 0;

  DateTime? lastSyncTime;

  /// Recent events for this server, newest first. See [ServerActivity].
  final List<ServerActivity> activity = <ServerActivity>[];

  static const int maxActivity = 30;

  void addActivity(ServerActivity entry) {
    activity.insert(0, entry);
    if (activity.length > maxActivity) {
      activity.removeRange(maxActivity, activity.length);
    }
  }

  /// Commands sent from the terminal this app session, newest first,
  /// without duplicates.
  final List<String> commandHistory = <String>[];

  static const int maxCommandHistory = 30;

  void rememberCommand(String command) {
    final String trimmed = command.trim();
    if (trimmed.isEmpty) {
      return;
    }
    commandHistory
      ..remove(trimmed)
      ..insert(0, trimmed);
    if (commandHistory.length > maxCommandHistory) {
      commandHistory.removeRange(maxCommandHistory, commandHistory.length);
    }
  }

  /// Clears console and presence state before a fresh launch.
  void resetForLaunch() {
    replaceConsole('');
    consoleOffset = 0;
    onlinePlayers.clear();
    hasReportedWorldLoading = false;
  }

  /// Replaces the console buffer, keeping only the newest lines.
  void replaceConsole(String output) {
    _consoleGeneration++;
    _consoleLineCount = 0;
    _consoleLineHasText = false;
    _recordConsoleLines(output);
    consoleOutput = ConsoleParser.capLines(output);
  }

  /// Appends to the console buffer, keeping only the newest lines.
  void appendConsole(String output) {
    if (output.isEmpty) {
      return;
    }
    if (!hasReportedWorldLoading) {
      final String lastLine = consoleOutput.substring(consoleOutput.lastIndexOf('\n') + 1);
      hasReportedWorldLoading = ConsoleParser.reportsWorldLoading(
        ConsoleParser.cleanLine(lastLine + output.split('\n').first),
      );
    }
    _recordConsoleLines(output);
    consoleOutput = ConsoleParser.capLines(consoleOutput + output);
  }

  void _recordConsoleLines(String output) {
    final List<String> lines = output.split('\n');
    for (int index = 0; index < lines.length; index++) {
      if (index != 0) _consoleLineHasText = false;
      final String line = ConsoleParser.cleanLine(lines[index]).trim();
      if (!_consoleLineHasText && line.isNotEmpty) {
        _consoleLineCount++;
        _consoleLineHasText = true;
      }
      if (!hasReportedWorldLoading) {
        hasReportedWorldLoading = ConsoleParser.reportsWorldLoading(line);
      }
    }
  }

  /// Applies join/leave events in order. Returns true if the online set changed.
  bool applyPresence(Iterable<PlayerPresenceEvent> events) {
    final Set<String> before = Set<String>.of(onlinePlayers);
    for (final PlayerPresenceEvent event in events) {
      switch (event.change) {
        case PlayerPresenceChange.joined:
          onlinePlayers.add(event.player);
        case PlayerPresenceChange.left:
          onlinePlayers.remove(event.player);
      }
    }
    return !_sameSet(before, onlinePlayers);
  }

  /// Adds [players] to [knownPlayers]. Returns true if any were new.
  bool rememberPlayers(Iterable<String> players) {
    final int before = knownPlayers.length;
    knownPlayers.addAll(players);
    return knownPlayers.length != before;
  }

  List<String> get sortedKnownPlayers => sortedCaseInsensitive(knownPlayers);

  List<String> get sortedOnlinePlayers => sortedCaseInsensitive(onlinePlayers);

  static List<String> sortedCaseInsensitive(Iterable<String> values) {
    return values.toList()
      ..sort((String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  static bool _sameSet(Set<String> a, Set<String> b) {
    return a.length == b.length && a.containsAll(b);
  }
}
