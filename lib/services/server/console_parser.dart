/// Pure-Dart parsing of Minecraft server console output.
///
/// Nothing in this file touches Flutter, platform channels or storage, so it
/// can be unit tested directly (see `test/unit/console_parser_test.dart`).
library;

/// Whether a player joined or left, as reported by a console line.
enum PlayerPresenceChange { joined, left }

/// A single "X joined the game" / "X left the game" event, in console order.
class PlayerPresenceEvent {
  const PlayerPresenceEvent(this.player, this.change);

  final String player;
  final PlayerPresenceChange change;

  @override
  bool operator ==(Object other) =>
      other is PlayerPresenceEvent &&
      other.player == player &&
      other.change == change;

  @override
  int get hashCode => Object.hash(player, change);

  @override
  String toString() => 'PlayerPresenceEvent($player, ${change.name})';
}

/// Severity of a console line, used to colour it in the terminal.
enum ConsoleLineLevel { info, warn, error }

/// Everything [ConsoleParser.scan] could learn from a chunk of console output.
class ConsoleScan {
  const ConsoleScan({
    required this.presenceEvents,
    required this.mentionedPlayers,
    required this.playerUuids,
  });

  /// Join/leave events in the order they appeared. Apply them in order to get
  /// the correct online set (a player can join and leave in the same chunk).
  final List<PlayerPresenceEvent> presenceEvents;

  /// Every player name seen in a join, leave or UUID line, in first-seen order.
  final List<String> mentionedPlayers;

  /// Player name -> UUID, from `UUID of player X is <uuid>` lines.
  final Map<String, String> playerUuids;

  bool get isEmpty =>
      presenceEvents.isEmpty && mentionedPlayers.isEmpty && playerUuids.isEmpty;
}

class ConsoleParser {
  const ConsoleParser._();

  /// How many lines of console history are kept in memory per server.
  static const int maxConsoleLines = 500;

  static final RegExp _ansiEscapePattern = RegExp(r'\x1B\[[0-9;]*[a-zA-Z]');

  static final RegExp _joinPattern = RegExp(
    r'(?:\]:\s+|\]\s+|^)([A-Za-z0-9_\.\*\-\s]{3,24})\s+joined the game\b',
    caseSensitive: false,
  );

  static final RegExp _leavePattern = RegExp(
    r'(?:\]:\s+|\]\s+|^)([A-Za-z0-9_\.\*\-\s]{3,24})\s+left the game\b',
    caseSensitive: false,
  );

  static final RegExp _uuidMentionPattern = RegExp(
    r'\bUUID of player ([A-Za-z0-9_\.\*\-]{3,24})\b',
    caseSensitive: false,
  );

  static final RegExp _playerUuidPattern = RegExp(
    r'\bUUID of player ([A-Za-z0-9_\.\*\-]{3,24}) is ([0-9a-fA-F-]{32,36})\b',
    caseSensitive: false,
  );

  /// Removes ANSI colour codes and carriage returns from a single line.
  static String cleanLine(String line) {
    return line.replaceAll(_ansiEscapePattern, '').replaceAll('\r', '');
  }

  static final RegExp _warnPattern = RegExp(r'[/\s\[](WARN|WARNING)\]');
  static final RegExp _errorPattern = RegExp(r'[/\s\[](ERROR|SEVERE|FATAL)\]');
  static final RegExp _stackTracePattern = RegExp(
    r'^\s+at\s+[\w.$<>]+\(|^Caused by:|^Exception in thread|^\s*\.\.\. \d+ more',
  );

  static final RegExp _worldLoadingPattern = RegExp(
    r'(?:^|\]:?\s+)(?:Preparing level\b|Preparing start region\b|Preparing spawn area\b)',
    caseSensitive: false,
  );

  static bool reportsWorldLoading(String cleanedLine) =>
      _worldLoadingPattern.hasMatch(cleanedLine);

  /// Console text split into display lines, with colour codes removed.
  static List<String> displayLines(String output) {
    if (output.isEmpty) {
      return const <String>[];
    }
    final List<String> lines = output.split('\n').map(cleanLine).toList();
    while (lines.isNotEmpty && lines.last.trim().isEmpty) {
      lines.removeLast();
    }
    return lines;
  }

  /// Severity of one (already cleaned) line, from the log level tag
  /// (`[Server thread/WARN]`, `[12:00:00 ERROR]`) or a Java stack trace.
  static ConsoleLineLevel levelOf(String line) {
    if (_errorPattern.hasMatch(line) || _stackTracePattern.hasMatch(line)) {
      return ConsoleLineLevel.error;
    }
    if (_warnPattern.hasMatch(line)) {
      return ConsoleLineLevel.warn;
    }
    return ConsoleLineLevel.info;
  }

  /// Keeps only the last [maxLines] lines of [output].
  static String capLines(String output, {int maxLines = maxConsoleLines}) {
    final List<String> lines = output.split('\n');
    if (lines.length <= maxLines) {
      return output;
    }
    return lines.sublist(lines.length - maxLines).join('\n');
  }

  /// Scans [output] for player joins, leaves and UUID announcements.
  static ConsoleScan scan(String output) {
    final List<PlayerPresenceEvent> events = <PlayerPresenceEvent>[];
    final Set<String> mentioned = <String>{};
    final Map<String, String> uuids = <String, String>{};

    if (output.isEmpty) {
      return ConsoleScan(
        presenceEvents: events,
        mentionedPlayers: const <String>[],
        playerUuids: uuids,
      );
    }

    for (final String rawLine in output.split('\n')) {
      final String line = cleanLine(rawLine);

      final String? joined = _trimmedGroup(_joinPattern.firstMatch(line));
      if (joined != null) {
        events.add(PlayerPresenceEvent(joined, PlayerPresenceChange.joined));
      }
      final String? left = _trimmedGroup(_leavePattern.firstMatch(line));
      if (left != null) {
        events.add(PlayerPresenceEvent(left, PlayerPresenceChange.left));
      }

      final RegExpMatch? uuidMatch = _playerUuidPattern.firstMatch(line);
      if (uuidMatch != null) {
        final String? player = _trimmedGroup(uuidMatch);
        final String uuid = (uuidMatch.group(2) ?? '').trim();
        if (player != null && uuid.isNotEmpty) {
          mentioned.add(player);
          uuids[player] = uuid;
        }
      }

      final String? mention =
          joined ?? left ?? _trimmedGroup(_uuidMentionPattern.firstMatch(line));
      if (mention != null) {
        mentioned.add(mention);
      }
    }

    return ConsoleScan(
      presenceEvents: events,
      mentionedPlayers: mentioned.toList(),
      playerUuids: uuids,
    );
  }

  static String? _trimmedGroup(RegExpMatch? match) {
    final String? value = match?.group(1)?.trim();
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }
}
