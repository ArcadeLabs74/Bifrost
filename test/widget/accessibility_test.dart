import 'dart:async';

import 'package:bifrost/Components/inline_error_panel.dart';
import 'package:bifrost/Components/material_expressive_button.dart';
import 'package:bifrost/Components/server_card.dart';
import 'package:bifrost/Components/server_lifecycle_controls.dart';
import 'package:bifrost/Components/server_status_badge.dart';
import 'package:bifrost/Components/theme.dart';
import 'package:bifrost/Models/action_result.dart';
import 'package:bifrost/Models/bifrost_server.dart';
import 'package:bifrost/Models/player_record.dart';
import 'package:bifrost/Models/server_phase.dart';
import 'package:bifrost/Pages/google_drive_sync_page.dart';
import 'package:bifrost/Pages/server_players_page.dart';
import 'package:bifrost/Pages/server_terminal_page.dart';
import 'package:bifrost/Pages/server_world_page.dart';
import 'package:bifrost/Services/google_drive_sync_service.dart';
import 'package:bifrost/Services/server_manager_service.dart';
import 'package:bifrost/Services/Server/server_session.dart';
import 'package:bifrost/Components/material_compat.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:googleapis/drive/v3.dart' as drive;

void main() {
  for (final Brightness brightness in Brightness.values) {
    for (final BifrostTheme theme in AppTheme.allThemes) {
      test('${theme.name} has readable text in ${brightness.name}', () {
        _checkThemeContrast(
          AppTheme.buildTheme(theme.id, brightness: brightness),
        );
      });
    }
    test('sample wallpaper colours are readable in ${brightness.name}', () {
      for (final Color seed in <Color>[
        Colors.purple,
        Colors.orange,
        Colors.teal,
      ]) {
        _checkThemeContrast(
          AppTheme.buildTheme(
            AppTheme.dynamicThemeId,
            brightness: brightness,
            dynamicScheme: ColorScheme.fromSeed(
              seedColor: seed,
              brightness: brightness,
            ),
          ),
        );
      }
    });
  }

  testWidgets('world backup failure stays visible at 200% and can be retried', (
    WidgetTester tester,
  ) async {
    final _ServerManager manager = _ServerManager();
    addTearDown(manager.dispose);
    await _pumpLargeText(
      tester,
      WorldPage(serverPath: _server.path, serverManager: manager),
    );

    final Finder download = find.text('Download');
    final Finder drive = find.text('Google Drive');
    if (GoogleDriveSyncService.isAvailable) {
      expect(tester.getTopLeft(drive).dy, greaterThan(tester.getTopLeft(download).dy));
    } else {
      expect(drive, findsNothing);
    }
    expect(
      tester
          .renderObject<RenderParagraph>(find.text('Copy world to backups'))
          .didExceedMaxLines,
      isFalse,
    );
    await tester.tap(download);
    await tester.pumpAndSettle();

    final Finder panel = find.byType(InlineErrorPanel);
    const String failure =
        'The backup folder is full. Free up space and try again.';
    expect(find.text(failure), findsOneWidget);
    expect(
      find.descendant(
        of: panel,
        matching: find.byWidgetPredicate(
          (Widget widget) =>
              widget is Semantics && widget.properties.liveRegion == true,
        ),
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 10));
    expect(panel, findsOneWidget);

    final Completer<ActionResult> completed = Completer<ActionResult>();
    manager.exportResult = completed.future;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(manager.exportAttempts, 2);
    expect(find.text(failure), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Retry'))
          .onPressed,
      isNull,
    );

    completed.complete(const ActionSuccess('World exported'));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(find.text('World exported'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('regenerating a world again requires a new confirmation', (
    WidgetTester tester,
  ) async {
    final _ServerManager manager = _ServerManager();
    addTearDown(manager.dispose);
    await _pumpLargeText(
      tester,
      WorldPage(serverPath: _server.path, serverManager: manager),
    );

    final Finder generate = find.text('Generate');
    await tester.scrollUntilVisible(generate, 180);
    await tester.pumpAndSettle();
    await tester.tap(generate);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Generate new world'));
    await tester.pumpAndSettle();
    expect(manager.regenerationAttempts, 1);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Generate a new world?'), findsOneWidget);
    expect(manager.regenerationAttempts, 1);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(InlineErrorPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('player list loading recovers at 200% text size', (
    WidgetTester tester,
  ) async {
    final _ServerManager manager = _ServerManager()..failPlayers = true;
    addTearDown(manager.dispose);
    await _pumpLargeText(
      tester,
      ServerPlayersPage(serverPath: _server.path, serverManager: manager),
    );

    expect(
      find.text('Couldn’t load players. Storage is unavailable.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    manager.failPlayers = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(InlineErrorPanel), findsNothing);
    final Finder whitelist = find.text('Whitelist');
    final Finder op = find.text('OP');
    expect(
      tester.getTopLeft(op).dy,
      greaterThan(tester.getTopLeft(whitelist).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Drive loading and upload failures retry at 200% text size', (
    WidgetTester tester,
  ) async {
    final _ServerManager manager = _ServerManager();
    final _DriveService driveService = _DriveService();
    addTearDown(manager.dispose);
    await _pumpLargeText(
      tester,
      GoogleDriveSyncPage(
        serverPath: _server.path,
        serverManager: manager,
        driveService: driveService,
      ),
    );

    expect(
      find.text('Couldn’t load Google Drive data. No connection.'),
      findsOneWidget,
    );
    driveService.failLoad = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(driveService.loadAttempts, 2);
    expect(find.byType(InlineErrorPanel), findsNothing);

    final Finder sync = find.text('Sync Now');
    await tester.ensureVisible(sync);
    await tester.pumpAndSettle();
    await tester.tap(sync);
    await tester.pumpAndSettle();
    final Finder error = find.text('The upload timed out.');
    expect(error, findsOneWidget);
    await tester.ensureVisible(find.text('Retry'));
    await tester.pumpAndSettle();
    manager.syncResult = const ActionSuccess('Uploaded');
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(manager.syncAttempts, 2);
    expect(error, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('server card keeps its name and status separate at 200%', (
    WidgetTester tester,
  ) async {
    final _ServerManager manager = _ServerManager();
    addTearDown(manager.dispose);
    await _pumpLargeText(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ServerCard(
            name: _server.name,
            version: _server.version,
            serverType: _server.type,
            phase: _server.phase,
            memoryLabel: _server.memoryLabel,
            buildLifecycleControls: (List<Widget> actions) =>
                ServerLifecycleControls(
                  server: _server,
                  serverManager: manager,
                  trailingActions: actions,
                ),
          ),
        ),
      ),
    );

    final Finder name = find.text(_server.name);
    expect(
      tester.renderObject<RenderParagraph>(name).didExceedMaxLines,
      isFalse,
    );
    expect(
      tester.getTopLeft(find.text(_server.status)).dy,
      greaterThan(tester.getBottomLeft(name).dy),
    );
    for (final IconData icon in <IconData>[
      Icons.rocket_launch_rounded,
      Icons.stop_circle_rounded,
    ]) {
      final Finder control = find.widgetWithIcon(
        MaterialExpressiveButton,
        icon,
      );
      expect(control, findsOneWidget);
      final Size size = tester.getSize(control);
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('terminal badges and quick commands fit at 200% text size', (
    WidgetTester tester,
  ) async {
    final _ServerManager manager = _ServerManager();
    addTearDown(manager.dispose);
    await _pumpLargeText(
      tester,
      TerminalPage(serverPath: _server.path, serverManager: manager),
    );

    expect(find.text(_server.consoleLabel), findsOneWidget);
    expect(
      tester.getSize(find.widgetWithText(ActionChip, 'History')).height,
      greaterThanOrEqualTo(48),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Jump to live counts new lines while reading older console output', (
    WidgetTester tester,
  ) async {
    final _ServerManager manager = _ServerManager()
      ..appendLog(List<String>.generate(80, (int i) => 'Line $i\n').join());
    addTearDown(manager.dispose);
    await _pumpLargeText(
      tester,
      TerminalPage(serverPath: _server.path, serverManager: manager),
    );

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 240));
    await tester.pumpAndSettle();
    expect(find.text('Jump to live'), findsOneWidget);
    manager.appendLog('New line A\nNew line B\n');
    await tester.pumpAndSettle();
    expect(find.text('Jump to live · 2 new'), findsOneWidget);
    await tester.tap(find.text('Jump to live · 2 new'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Jump to live'), findsNothing);
  });

  testWidgets('startup tiles assemble only when the runtime is running', (
    WidgetTester tester,
  ) async {
    Future<void> show(ServerPhase phase, {bool loaded = false}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ServerStatusBadge(
            phase: phase,
            hasReportedWorldLoading: loaded,
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    await show(ServerPhase.starting);
    expect(find.byTooltip('Preparing server'), findsOneWidget);
    await show(ServerPhase.starting, loaded: true);
    expect(find.byTooltip('Loading world'), findsOneWidget);
    expect(find.text('Running'), findsNothing);
    await show(ServerPhase.running);
    expect(find.text('Running'), findsOneWidget);
    await show(ServerPhase.stopping);
    expect(find.text('Stopping'), findsOneWidget);
    expect(find.text('Stopped'), findsNothing);
    await show(ServerPhase.stopped);
    expect(find.text('Stopped'), findsOneWidget);
  });
}

Future<void> _pumpLargeText(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(320, 680);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.buildTheme('main'),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

void _checkThemeContrast(ThemeData theme) {
  final ColorScheme colors = theme.colorScheme;
  final Map<String, (Color, Color)> pairs = <String, (Color, Color)>{
    'primary action': (colors.onPrimary, colors.primary),
    'primary container': (colors.onPrimaryContainer, colors.primaryContainer),
    'server header tint': (
      colors.onPrimaryContainer,
      Color.alphaBlend(
        colors.tertiary.withValues(alpha: 0.12),
        colors.primaryContainer,
      ),
    ),
    'secondary action': (colors.onSecondary, colors.secondary),
    'secondary container': (
      colors.onSecondaryContainer,
      colors.secondaryContainer,
    ),
    'tertiary action': (colors.onTertiary, colors.tertiary),
    'tertiary container': (
      colors.onTertiaryContainer,
      colors.tertiaryContainer,
    ),
    'error action': (colors.onError, colors.error),
    'inline error': (colors.onErrorContainer, colors.errorContainer),
    'page text': (colors.onSurface, theme.scaffoldBackgroundColor),
    'card text': (colors.onSurface, colors.surfaceContainerLow),
    'dialog text': (colors.onSurface, colors.surfaceContainerHigh),
    'muted text': (colors.onSurfaceVariant, colors.surfaceContainerHighest),
    'link text': (colors.primary, colors.surfaceContainerHighest),
    'error text': (colors.error, colors.surfaceContainerHighest),
    'snackbar text': (colors.onInverseSurface, colors.inverseSurface),
  };
  for (final MapEntry<String, (Color, Color)> pair in pairs.entries) {
    final double foreground = pair.value.$1.computeLuminance();
    final double background = pair.value.$2.computeLuminance();
    final double contrast = foreground > background
        ? (foreground + 0.05) / (background + 0.05)
        : (background + 0.05) / (foreground + 0.05);
    expect(contrast, greaterThanOrEqualTo(4.5), reason: pair.key);
  }
}

const BifrostServer _server = BifrostServer(
  name: 'Long Survival Server Name',
  path: '/servers/test-survival',
  type: 'Vanilla',
  version: '1.21.4',
  memoryLabel: '2.0 GB',
  consoleLabel: 'Waiting for server output',
);

class _ServerManager extends ChangeNotifier implements ServerManagerService {
  final ServerSession _console = ServerSession();
  bool failPlayers = false;
  int exportAttempts = 0;
  int regenerationAttempts = 0;
  int syncAttempts = 0;
  Future<ActionResult> exportResult = Future<ActionResult>.value(
    const ActionFailure(
      'The backup folder is full. Free up space and try again.',
    ),
  );
  ActionResult syncResult = const ActionFailure('The upload timed out.');

  @override
  BifrostServer? serverByPath(String path) =>
      path == _server.path ? _server : null;

  @override
  Future<String> resolveWorldDirectoryPath(BifrostServer server) async =>
      '${server.path}/world';

  @override
  Future<ActionResult> exportWorldBackup(BifrostServer server) {
    exportAttempts++;
    return exportResult;
  }

  @override
  Future<ActionResult> regenerateWorld(BifrostServer server) async {
    regenerationAttempts++;
    return const ActionFailure('The current world could not be backed up.');
  }

  @override
  Future<Map<String, List<String>>> readPlayerAccessLists(
    BifrostServer server,
  ) async {
    if (failPlayers) throw Exception('Storage is unavailable.');
    return <String, List<String>>{
      'whitelist': <String>['Player'],
    };
  }

  @override
  Future<List<PlayerRecord>> readPlayerRecords(BifrostServer server) async =>
      <PlayerRecord>[];

  @override
  List<String> knownPlayersFor(String serverPath) => <String>[];

  @override
  Future<void> refreshServerStatusFor(String serverPath) async {}

  @override
  String consoleOutputFor(String serverPath) => _console.consoleOutput;

  @override
  ({int generation, int lines}) consoleCursorFor(String serverPath) =>
      _console.consoleCursor;

  void appendLog(String output) {
    _console.appendConsole(output);
    notifyListeners();
  }

  @override
  bool get isSyncing => false;

  @override
  int playtimeFor(String serverPath) => 130;

  @override
  DateTime? lastSyncTimeFor(String serverPath) => DateTime(2026, 12, 6, 13, 10);

  @override
  Future<ActionResult> syncWorldToGoogleDrive(BifrostServer server) async {
    syncAttempts++;
    return syncResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DriveService implements GoogleDriveSyncService {
  bool failLoad = true;
  int loadAttempts = 0;

  @override
  final GoogleDriveUser currentUser = GoogleDriveUser(
    email: 'player@example.com',
    displayName: 'Player',
  );

  @override
  Stream<GoogleDriveUser?> get onCurrentUserChanged =>
      const Stream<GoogleDriveUser?>.empty();

  @override
  Future<List<drive.File>> listAvailableWorldSyncFiles() async {
    loadAttempts++;
    if (failLoad) throw Exception('No connection.');
    return <drive.File>[];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
