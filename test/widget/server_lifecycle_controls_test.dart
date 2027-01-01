import 'dart:async';

import 'package:bifrost/components/material_compat.dart';
import 'package:bifrost/components/material_expressive_button.dart';
import 'package:bifrost/components/server_lifecycle_controls.dart';
import 'package:bifrost/l10n/app_localizations.dart';
import 'package:bifrost/l10n/strings.dart';
import 'package:bifrost/components/server_status_badge.dart';
import 'package:bifrost/models/action_result.dart';
import 'package:bifrost/models/bifrost_server.dart';
import 'package:bifrost/models/server_phase.dart';
import 'package:bifrost/services/server_manager_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final Finder start = find.widgetWithIcon(
    MaterialExpressiveButton,
    Icons.rocket_launch_rounded,
  );
  final Finder stop = find.widgetWithIcon(
    MaterialExpressiveButton,
    Icons.stop_circle_rounded,
  );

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

  testWidgets('Hindi controls and status remain accessible at 200% text', (tester) async {
    final manager = _Manager();
    addTearDown(manager.dispose);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('hi'),
      localizationsDelegates: appDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: SizedBox(
            width: 320,
            child: Column(
              children: [
                const ServerStatusBadge(phase: ServerPhase.running),
                ServerLifecycleControls(
                  server: manager.server,
                  serverManager: manager,
                  showRestart: true,
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('सर्वर फिर शुरू करें'), findsOneWidget);
    expect(find.text('चालू'), findsOneWidget);
    expect(find.bySemanticsLabel('स्थिति: चालू'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final bool running in <bool>[false, true]) {
    testWidgets(
      '${running ? "Stop" : "Start"} borrows width and rebounds on cancel',
      (WidgetTester tester) async {
        final manager = _Manager();
        if (running) manager.setPhase(ServerPhase.running);
        await pumpControls(tester, manager);
        final button = running ? stop : start;
        final neighbor = running ? start : stop;
        final before = tester.getRect(button);
        final other = tester.getRect(neighbor);
        final gesture = await tester.startGesture(before.center);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 90));
        expect(tester.getSize(button).width, greaterThan(before.width));
        expect(tester.getSize(neighbor).width, lessThan(other.width));
        expect(tester.getRect(start).left, running ? other.left : before.left);
        expect(
          tester.getRect(stop).right,
          closeTo(running ? before.right : other.right, 0.01),
        );
        await gesture.cancel();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(tester.getSize(button).width, lessThan(before.width));
        await tester.pumpAndSettle();
        expect(tester.getRect(button), before);
        expect(manager.eulaChecks, 0);
      },
    );
  }

  testWidgets('separate Start and Stop controls follow the server phase', (
    WidgetTester tester,
  ) async {
    final _Manager manager = _Manager();
    await pumpControls(tester, manager);

    expect(tester.getSize(start).width, tester.getSize(stop).width);
    expect(tester.widget<MaterialExpressiveButton>(start).onPressed, isNotNull);
    expect(tester.widget<MaterialExpressiveButton>(stop).onPressed, isNull);
    await tester.tap(start);
    await tester.tap(start);
    await tester.pumpAndSettle();

    expect(tester.widget<MaterialExpressiveButton>(start).onPressed, isNull);
    expect(
      tester.getSize(start).width,
      greaterThan(tester.getSize(stop).width),
    );
    expect(manager.eulaChecks, 1);

    manager.eula.complete(true);
    await tester.pump();
    expect(manager.server.phase, ServerPhase.starting);
    expect(tester.widget<MaterialExpressiveButton>(start).isActive, isTrue);
    expect(tester.widget<MaterialExpressiveButton>(stop).onPressed, isNull);

    manager.setPhase(ServerPhase.running);
    await tester.pumpAndSettle();
    expect(tester.widget<MaterialExpressiveButton>(start).onPressed, isNull);
    expect(tester.widget<MaterialExpressiveButton>(stop).onPressed, isNotNull);
    expect(
      tester.getSize(stop).width,
      greaterThan(tester.getSize(start).width),
    );
  });

  testWidgets('Stop stays expanded during shutdown with reduced motion', (
    WidgetTester tester,
  ) async {
    final _Manager manager = _Manager()..setPhase(ServerPhase.running);
    await pumpControls(tester, manager, reduceMotion: true);

    final Finder restart = find.byTooltip('Restart server');
    final Offset idleRestart = tester.getCenter(restart);
    await tester.tap(stop);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    expect(tester.getCenter(restart), idleRestart);

    expect(manager.server.phase, ServerPhase.stopping);
    expect(tester.widget<MaterialExpressiveButton>(start).isActive, isFalse);
    expect(tester.widget<MaterialExpressiveButton>(start).onPressed, isNull);
    expect(tester.widget<MaterialExpressiveButton>(stop).isActive, isTrue);
    expect(tester.widget<MaterialExpressiveButton>(stop).onPressed, isNull);

    manager.stop.complete(const ActionFailure('Could not stop the server.'));
    manager.setPhase(ServerPhase.running);
    await tester.pump();

    expect(find.text('Could not stop the server.'), findsOneWidget);
    expect(tester.widget<MaterialExpressiveButton>(stop).onPressed, isNotNull);
  });

  testWidgets('Cancelling the EULA restores Start', (
    WidgetTester tester,
  ) async {
    final _Manager manager = _Manager();
    await pumpControls(tester, manager, reduceMotion: true);

    await tester.tap(start);
    manager.eula.complete(false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(manager.server.phase, ServerPhase.offline);
    expect(tester.widget<MaterialExpressiveButton>(start).isActive, isFalse);
    expect(tester.widget<MaterialExpressiveButton>(start).onPressed, isNotNull);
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
