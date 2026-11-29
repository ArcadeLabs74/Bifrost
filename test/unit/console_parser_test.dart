import 'package:bifrost/Services/Server/console_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ConsoleParser.scan', () {
    test('detects joins and leaves in order', () {
      const String output =
          '[12:00:01] [Server thread/INFO]: Steve joined the game\n'
          '[12:00:05] [Server thread/INFO]: Alex joined the game\n'
          '[12:01:00] [Server thread/INFO]: Steve left the game\n';

      final ConsoleScan scan = ConsoleParser.scan(output);

      expect(scan.presenceEvents, const <PlayerPresenceEvent>[
        PlayerPresenceEvent('Steve', PlayerPresenceChange.joined),
        PlayerPresenceEvent('Alex', PlayerPresenceChange.joined),
        PlayerPresenceEvent('Steve', PlayerPresenceChange.left),
      ]);
      expect(scan.mentionedPlayers, <String>['Steve', 'Alex']);
    });

    test('strips ANSI colour codes and carriage returns', () {
      const String output =
          '\x1B[32m[12:00:01 INFO]: Notch joined the game\x1B[0m\r\n';

      final ConsoleScan scan = ConsoleParser.scan(output);

      expect(scan.presenceEvents.single.player, 'Notch');
    });

    test('captures UUID announcements', () {
      const String output =
          '[User Authenticator #1/INFO]: UUID of player Steve is '
          '8667ba71-b85a-4004-af54-457a9734eed7\n';

      final ConsoleScan scan = ConsoleParser.scan(output);

      expect(scan.playerUuids, <String, String>{
        'Steve': '8667ba71-b85a-4004-af54-457a9734eed7',
      });
      expect(scan.mentionedPlayers, <String>['Steve']);
      expect(scan.presenceEvents, isEmpty);
    });

    test('ignores unrelated lines', () {
      final ConsoleScan scan = ConsoleParser.scan(
        '[12:00:00 INFO]: Done (3.2s)! For help, type "help"\n'
        '[12:00:00 INFO]: Preparing spawn area: 84%\n',
      );

      expect(scan.isEmpty, isTrue);
    });

    test('handles empty output', () {
      expect(ConsoleParser.scan('').isEmpty, isTrue);
    });
  });

  group('ConsoleParser.capLines', () {
    test('returns short output unchanged', () {
      expect(ConsoleParser.capLines('a\nb\nc', maxLines: 5), 'a\nb\nc');
    });

    test('keeps only the newest lines', () {
      expect(ConsoleParser.capLines('1\n2\n3\n4\n5', maxLines: 2), '4\n5');
    });

    test('defaults to maxConsoleLines', () {
      final String output = List<String>.generate(
        ConsoleParser.maxConsoleLines + 10,
        (int i) => 'line $i',
      ).join('\n');

      final List<String> capped = ConsoleParser.capLines(output).split('\n');

      expect(capped.length, ConsoleParser.maxConsoleLines);
      expect(capped.first, 'line 10');
    });
  });

  group('ConsoleParser.levelOf', () {
    test('detects vanilla and Paper level tags', () {
      expect(ConsoleParser.levelOf('[12:00:00] [Server thread/WARN]: Can\'t keep up!'), ConsoleLineLevel.warn);
      expect(ConsoleParser.levelOf('[12:00:00 WARN]: Something odd'), ConsoleLineLevel.warn);
      expect(ConsoleParser.levelOf('[12:00:00] [Server thread/ERROR]: Failed'), ConsoleLineLevel.error);
      expect(ConsoleParser.levelOf('[12:00:00 INFO]: Done (3.2s)!'), ConsoleLineLevel.info);
    });

    test('marks stack trace lines as errors', () {
      expect(ConsoleParser.levelOf('\tat net.minecraft.server.Main.main(Main.java:42)'), ConsoleLineLevel.error);
      expect(ConsoleParser.levelOf('Caused by: java.io.IOException: disk full'), ConsoleLineLevel.error);
    });
  });

  group('ConsoleParser.displayLines', () {
    test('strips colour codes and trailing blank lines', () {
      expect(
        ConsoleParser.displayLines('\x1B[32mhello\x1B[0m\r\nworld\n\n'),
        <String>['hello', 'world'],
      );
    });
  });
}
