import 'package:bifrost/Services/Server/console_parser.dart';
import 'package:bifrost/Services/Server/server_event_notifier.dart';
import 'package:bifrost/Services/Server/server_session.dart';
import 'package:bifrost/Services/Server/server_state_labels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ServerSession', () {
    test('applyPresence reports changes and applies events in order', () {
      final ServerSession session = ServerSession();

      final bool changed = session.applyPresence(const <PlayerPresenceEvent>[
        PlayerPresenceEvent('Steve', PlayerPresenceChange.joined),
        PlayerPresenceEvent('alex', PlayerPresenceChange.joined),
        PlayerPresenceEvent('Steve', PlayerPresenceChange.left),
      ]);

      expect(changed, isTrue);
      expect(session.sortedOnlinePlayers, <String>['alex']);

      final bool changedAgain = session.applyPresence(const <PlayerPresenceEvent>[
        PlayerPresenceEvent('alex', PlayerPresenceChange.joined),
      ]);
      expect(changedAgain, isFalse);
    });

    test('rememberPlayers only reports new names', () {
      final ServerSession session = ServerSession();

      expect(session.rememberPlayers(<String>['Steve']), isTrue);
      expect(session.rememberPlayers(<String>['Steve']), isFalse);
      expect(session.rememberPlayers(<String>['Steve', 'Alex']), isTrue);
      expect(session.sortedKnownPlayers, <String>['Alex', 'Steve']);
    });

    test('resetForLaunch clears console and online players but keeps history', () {
      final ServerSession session = ServerSession()
        ..consoleOutput = 'old'
        ..consoleOffset = 42
        ..playtimeSeconds = 10;
      session.onlinePlayers.add('Steve');
      session.knownPlayers.add('Steve');

      session.resetForLaunch();

      expect(session.consoleOutput, isEmpty);
      expect(session.consoleOffset, 0);
      expect(session.onlinePlayers, isEmpty);
      expect(session.knownPlayers, <String>{'Steve'});
      expect(session.playtimeSeconds, 10);
    });

    test('appendConsole caps the buffer', () {
      final ServerSession session = ServerSession();
      final String chunk = List<String>.filled(
        ConsoleParser.maxConsoleLines,
        'x',
      ).join('\n');

      session.appendConsole(chunk);
      session.appendConsole('\nnewest');

      final List<String> lines = session.consoleOutput.split('\n');
      expect(lines.length, ConsoleParser.maxConsoleLines);
      expect(lines.last, 'newest');
      expect(session.consoleCursor.lines, ConsoleParser.maxConsoleLines + 1);
    });

    test('the unread cursor counts split lines once and resets on replacement', () {
      final ServerSession session = ServerSession();
      session.appendConsole('Par');
      session.appendConsole('tial\r\n\nNext');
      session.appendConsole(' line\r\n');

      expect(session.consoleCursor, (generation: 0, lines: 2));
      session.replaceConsole('Restored output\n');
      expect(session.consoleCursor, (generation: 1, lines: 1));
      session.resetForLaunch();
      expect(session.consoleCursor, (generation: 2, lines: 0));
    });

    test('world loading follows reported console output and resets on launch', () {
      final ServerSession session = ServerSession()
        ..appendConsole('[Server thread/INFO]: Starting Minecraft\n')
        ..appendConsole('[Server thread/INFO]: Prepar');
      expect(session.hasReportedWorldLoading, isFalse);

      session.appendConsole('ing level "world"\n');
      expect(session.hasReportedWorldLoading, isTrue);
      session.resetForLaunch();
      expect(session.hasReportedWorldLoading, isFalse);
    });
  });

  group('ServerStateLabels', () {
    test('maps native states to UI labels', () {
      expect(ServerStateLabels.status('running'), 'Running');
      expect(ServerStateLabels.console('running'), 'Live');
      expect(ServerStateLabels.status('error'), 'Error');
      expect(ServerStateLabels.console('error'), 'Crashed');
      expect(ServerStateLabels.status('idle'), 'Offline');
      expect(ServerStateLabels.status('something-new'), 'Offline');
    });

    test('isActive covers the whole JVM lifetime', () {
      expect(ServerStateLabels.isActive('starting'), isTrue);
      expect(ServerStateLabels.isActive('running'), isTrue);
      expect(ServerStateLabels.isActive('stopping'), isTrue);
      expect(ServerStateLabels.isActive('stopped'), isFalse);
      expect(ServerStateLabels.isActive('error'), isFalse);
      expect(ServerStateLabels.isActive('idle'), isFalse);
    });
  });

  group('ServerEventNotifier.pickLanAddress', () {
    test('prefers 192.168.x.x addresses', () {
      expect(
        ServerEventNotifier.pickLanAddress(<String>['10.0.0.5', '192.168.1.20']),
        '192.168.1.20:25565',
      );
    });

    test('skips loopback, link-local and zero addresses', () {
      expect(
        ServerEventNotifier.pickLanAddress(
          <String>['127.0.0.1', '169.254.3.4', '0.0.0.0', '10.0.0.5'],
        ),
        '10.0.0.5:25565',
      );
    });

    test('returns null when nothing is usable', () {
      expect(ServerEventNotifier.pickLanAddress(<String>['127.0.0.1']), isNull);
    });
  });
}
