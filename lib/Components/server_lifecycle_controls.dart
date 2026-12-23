import 'package:bifrost/Components/action_result_snack_bar.dart';
import 'package:bifrost/Components/eulawindow.dart';
import 'package:bifrost/Components/expressive_motion.dart';
import 'package:bifrost/Components/material_compat.dart';
import 'package:bifrost/Models/action_result.dart';
import 'package:bifrost/Models/bifrost_server.dart';
import 'package:bifrost/Models/server_phase.dart';
import 'package:bifrost/Services/server_manager_service.dart';
import 'package:bifrost/Utils/settings_repository.dart';

class ServerLifecycleControls extends StatefulWidget {
  const ServerLifecycleControls({
    super.key,
    required this.server,
    required this.serverManager,
    this.enabled = true,
    this.showRestart = false,
  });

  final BifrostServer server;
  final ServerManagerService serverManager;
  final bool enabled;
  final bool showRestart;

  @override
  State<ServerLifecycleControls> createState() =>
      _ServerLifecycleControlsState();
}

class _ServerLifecycleControlsState extends State<ServerLifecycleControls> {
  bool _checkingEula = false;

  Future<void> _start() async {
    final BifrostServer server = widget.server;
    final ServerManagerService manager = widget.serverManager;
    if (_checkingEula ||
        !widget.enabled ||
        server.isBusy ||
        !server.phase.canStart) {
      return;
    }

    setState(() => _checkingEula = true);
    try {
      final bool alreadyAccepted = await manager.isEulaAccepted(server);
      if (!mounted) return;
      if (!alreadyAccepted) {
        final bool accepted = await showEulaWindow(context) ?? false;
        if (!mounted || !accepted) return;
        final ActionResult result = await manager.acceptEula(server);
        if (!mounted) return;
        if (result.isFailure) {
          showActionResult(context, result);
          return;
        }
      }
    } finally {
      if (mounted) setState(() => _checkingEula = false);
    }

    if (mounted && widget.enabled && !widget.server.isBusy) {
      await _showResult(manager.startServer(server));
    }
  }

  Future<void> _showResult(Future<ActionResult> action) async {
    final ActionResult result = await action;
    if (mounted) showActionResult(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final bool reduceMotion =
        AppSettings.disableAnimations ||
        MediaQuery.disableAnimationsOf(context);
    final Duration duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 150);
    final BifrostServer server = widget.server;
    final ServerPhase phase = server.phase;
    final bool busy = server.isBusy || _checkingEula;
    final bool ready = widget.enabled && !busy;
    final bool stopAction = phase.canStop && !phase.isTransitioning;
    final bool useStopColors = stopAction || phase == ServerPhase.stopping;
    final Color busyBackground = useStopColors
        ? colors.errorContainer
        : colors.secondaryContainer;
    final Color busyForeground = useStopColors
        ? colors.onErrorContainer
        : colors.onSecondaryContainer;
    final String label = switch (phase) {
      ServerPhase.starting => 'Starting…',
      ServerPhase.stopping => 'Stopping…',
      ServerPhase.restarting => 'Restarting…',
      _ when server.isTestingRuntime => 'Testing Java…',
      ServerPhase.running => 'Stop',
      _ => _checkingEula ? 'Preparing…' : 'Start',
    };

    final VoidCallback? onPressed;
    if (ready && phase.canStart) {
      onPressed = _start;
    } else if (ready && stopAction) {
      onPressed = () => _showResult(widget.serverManager.stopServer(server));
    } else {
      onPressed = null;
    }

    final Widget content = Row(
      key: ValueKey<String>(label),
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (busy && !reduceMotion)
          SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              strokeCap: StrokeCap.round,
              padding: EdgeInsets.zero,
              color: busyForeground,
            ),
          )
        else
          Icon(
            busy
                ? Icons.hourglass_top_rounded
                : stopAction
                ? Icons.stop_rounded
                : Icons.play_arrow_rounded,
            size: 20,
          ),
        const SizedBox(width: 8),
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );

    final Widget primaryAction = FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        backgroundColor: stopAction ? colors.errorContainer : colors.primary,
        foregroundColor: stopAction
            ? colors.onErrorContainer
            : colors.onPrimary,
        disabledBackgroundColor: busy ? busyBackground : null,
        disabledForegroundColor: busy ? busyForeground : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(busy ? 14 : 28),
        ),
        animationDuration: duration,
        splashFactory: reduceMotion ? NoSplash.splashFactory : null,
      ),
      child: Semantics(
        label: label,
        liveRegion: true,
        excludeSemantics: true,
        child: reduceMotion
            ? content
            : AnimatedSwitcher(
                duration: duration,
                switchInCurve: ExpressiveMotion.fastEffects,
                switchOutCurve: Curves.easeIn,
                layoutBuilder: (Widget? current, List<Widget> previous) =>
                    Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        for (final Widget outgoing in previous)
                          TickerMode(enabled: false, child: outgoing),
                        ?current,
                      ],
                    ),
                child: content,
              ),
      ),
    );

    if (!widget.showRestart) return primaryAction;
    return Row(
      children: <Widget>[
        Expanded(child: primaryAction),
        const SizedBox(width: 8),
        IconButton.outlined(
          tooltip: 'Restart server',
          onPressed: ready && phase.canRestart
              ? () => _showResult(widget.serverManager.restartServer(server))
              : null,
          icon: const Icon(Icons.restart_alt_rounded),
          style: IconButton.styleFrom(
            minimumSize: const Size(48, 48),
            animationDuration: duration,
            splashFactory: reduceMotion ? NoSplash.splashFactory : null,
          ),
        ),
      ],
    );
  }
}
