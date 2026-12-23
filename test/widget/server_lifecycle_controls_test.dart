import 'dart:async';

import 'package:bifrost/Components/material_compat.dart';
import 'package:bifrost/Components/server_lifecycle_controls.dart';
import 'package:bifrost/Models/action_result.dart';
import 'package:bifrost/Models/bifrost_server.dart';
import 'package:bifrost/Models/server_phase.dart';
import 'package:bifrost/Services/server_manager_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpControls(
    WidgetTester tester,
    _Manager manager, {
    bool reduceMotion = false,
  }) async {
    addTearDown(manager.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(disableAnimations: reduceMotion),
            child: ListenableBuilder(
              listenable: manager,
              builder: (BuildContext context, Widget? child) =>
                  ServerLifecycleControls(
                    server: manager.server,
                    serverManager: manager,
                    showRestart: true,
                  ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('Start responds before the EULA check completes', (
    WidgetTester tester,
  ) async {
    final _Manager manager = _Manager();
    await pumpControls(tester, manager);

    final Finder button = find.byType(FilledButton);
    final Size idleSize = tester.getSize(button);
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();

    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Preparing…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.getSize(button), idleSize);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(manager.eulaChecks, 1);

    manager.eula.complete(true);
    await tester.pump();
    expect(find.text('Starting…'), findsOneWidget);

    manager.setPhase(ServerPhase.running);
    await tester.pumpAndSettle();
    expect(find.text('Stop'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.getSize(button), idleSize);
  });

  testWidgets('Stop shows a static pending state with reduced motion', (
    WidgetTester tester,
  ) async {
    final _Manager manager = _Manager()..setPhase(ServerPhase.running);
    await pumpControls(tester, manager, reduceMotion: true);

    await tester.tap(find.text('Stop'));
    await tester.pump();

    expect(find.text('Stopping…'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.hourglass_top_rounded), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    manager.stop.complete(const ActionFailure('Could not stop the server.'));
    manager.setPhase(ServerPhase.running);
    await tester.pump();

    expect(find.text('Could not stop the server.'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });

  testWidgets('Cancelling the EULA restores Start', (
    WidgetTester tester,
  ) async {
    final _Manager manager = _Manager();
    await pumpControls(tester, manager, reduceMotion: true);

    await tester.tap(find.text('Start'));
    manager.eula.complete(false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(manager.server.phase, ServerPhase.offline);
    expect(find.text('Preparing…'), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });
}

class _Manager extends ChangeNotifier implements ServerManagerService {
  BifrostServer server = const BifrostServer(
    name: 'Survival',
    version: '1.21.1',
    type: 'Vanilla',
    memoryLabel: '2 GB',
    path: '/servers/survival',
  );
  final Completer<bool> eula = Completer<bool>();
  final Completer<ActionResult> stop = Completer<ActionResult>();
  int eulaChecks = 0;

  void setPhase(ServerPhase phase) {
    server = server.copyWith(phase: phase);
    notifyListeners();
  }

  @override
  Future<bool> isEulaAccepted(BifrostServer server) {
    eulaChecks++;
    return eula.future;
  }

  @override
  Future<ActionResult> startServer(
    BifrostServer server, {
    bool partOfRestart = false,
  }) async {
    setPhase(ServerPhase.starting);
    return const ActionSuccess('Start requested');
  }

  @override
  Future<ActionResult> stopServer(BifrostServer server) {
    setPhase(ServerPhase.stopping);
    return stop.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
