import 'package:bifrost/Models/bifrost_server.dart';
import 'package:bifrost/Models/server_phase.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ServerPhase mapping', () {
    test('native states map to phases', () {
      expect(ServerPhase.fromNative('idle'), ServerPhase.offline);
      expect(ServerPhase.fromNative('starting'), ServerPhase.starting);
      expect(ServerPhase.fromNative('running'), ServerPhase.running);
      expect(ServerPhase.fromNative('stopping'), ServerPhase.stopping);
      expect(ServerPhase.fromNative('stopped'), ServerPhase.stopped);
      expect(ServerPhase.fromNative('error'), ServerPhase.error);
      expect(ServerPhase.fromNative('something-new'), ServerPhase.offline);
    });

    test('labels round-trip, for data stored by older versions', () {
      for (final ServerPhase phase in ServerPhase.values) {
        expect(ServerPhase.fromLabel(phase.label), phase);
      }
      expect(ServerPhase.fromLabel(null), ServerPhase.offline);
    });
  });

  group('ServerPhase guards', () {
    test('start only from a stopped state', () {
      expect(
        ServerPhase.values.where((ServerPhase p) => p.canStart),
        <ServerPhase>[ServerPhase.offline, ServerPhase.stopped, ServerPhase.error],
      );
    });

    test('files can only change while no JVM may be running', () {
      for (final ServerPhase phase in ServerPhase.values) {
        expect(phase.canChangeFiles, !phase.isActive, reason: phase.name);
      }
      expect(ServerPhase.running.canChangeFiles, isFalse);
      expect(ServerPhase.restarting.canChangeFiles, isFalse);
    });

    test('restart only while running; stop while starting or running', () {
      expect(ServerPhase.values.where((ServerPhase p) => p.canRestart), <ServerPhase>[ServerPhase.running]);
      expect(ServerPhase.starting.canStop, isTrue);
      expect(ServerPhase.running.canStop, isTrue);
      expect(ServerPhase.stopped.canStop, isFalse);
    });
  });

  group('ServerPhase transitions', () {
    test('every user action leads somewhere allowed', () {
      for (final ServerPhase phase in ServerPhase.values) {
        if (phase.canStart) {
          expect(phase.canTransitionTo(ServerPhase.starting), isTrue, reason: phase.name);
        }
        if (phase.canStop) {
          expect(phase.canTransitionTo(ServerPhase.stopping), isTrue, reason: phase.name);
        }
        if (phase.canRestart) {
          expect(phase.canTransitionTo(ServerPhase.restarting), isTrue, reason: phase.name);
        }
      }
    });

    test('every active phase can fail', () {
      for (final ServerPhase phase in ServerPhase.values.where((ServerPhase p) => p.isActive)) {
        expect(phase.canTransitionTo(ServerPhase.error), isTrue, reason: phase.name);
      }
    });

    test('a stopped server cannot jump straight to stopping', () {
      expect(ServerPhase.stopped.canTransitionTo(ServerPhase.stopping), isFalse);
    });

    test('restarting ignores late "running" reports from the old process', () {
      expect(ServerPhase.restarting.acceptsNativeReport(ServerPhase.running), isFalse);
      expect(ServerPhase.restarting.acceptsNativeReport(ServerPhase.stopped), isTrue);
      expect(ServerPhase.running.acceptsNativeReport(ServerPhase.stopped), isTrue);
    });
  });

  group('BifrostServer', () {
    const BifrostServer server = BifrostServer(
      name: 'Survival',
      version: '1.21.4',
      type: 'Vanilla',
      memoryLabel: '2.0 GB',
      path: '/s',
    );

    test('status, isOnline and isBusy derive from the phase', () {
      final BifrostServer running = server.copyWith(phase: ServerPhase.running);
      expect(running.status, 'Running');
      expect(running.isOnline, isTrue);
      expect(running.isBusy, isFalse);
      expect(server.copyWith(phase: ServerPhase.stopping).isBusy, isTrue);
      expect(server.copyWith(isTestingRuntime: true).isBusy, isTrue);
    });

    test('a phase change resets the console badge unless one is given', () {
      final BifrostServer tested = server.copyWith(consoleLabel: 'Runtime OK');
      expect(tested.consoleLabel, 'Runtime OK');
      expect(tested.copyWith(phase: ServerPhase.starting).consoleLabel, 'Bootstrapping');
      expect(
        tested.copyWith(phase: ServerPhase.error, consoleLabel: 'Launch Failed').consoleLabel,
        'Launch Failed',
      );
      expect(tested.copyWith(runtimeMessage: 'x').consoleLabel, 'Runtime OK');
    });
  });
}
