import 'package:bifrost/l10n/strings.dart';
import 'package:bifrost/components/action_result_snack_bar.dart';
import 'package:bifrost/components/eulawindow.dart';
import 'package:bifrost/components/material_compat.dart';
import 'package:bifrost/components/material_expressive_button.dart';
import 'package:bifrost/models/action_result.dart';
import 'package:bifrost/models/bifrost_server.dart';
import 'package:bifrost/models/server_phase.dart';
import 'package:bifrost/services/server_manager_service.dart';
import 'package:bifrost/utils/settings_repository.dart';

class ServerLifecycleControls extends StatefulWidget {
  const ServerLifecycleControls({
    super.key,
    required this.server,
    required this.serverManager,
    this.enabled = true,
    this.showRestart = false,
    this.trailingActions = const <Widget>[],
  });

  final BifrostServer server;
  final ServerManagerService serverManager;
  final bool enabled;
  final bool showRestart;
  final List<Widget> trailingActions;

  @override
  State<ServerLifecycleControls> createState() =>
      _ServerLifecycleControlsState();
}

class _ServerLifecycleControlsState extends State<ServerLifecycleControls> {
  bool _checkingEula = false;
  late double _startProgress = _startActive ? 1.0 : 0.0;
  late double _stopProgress = _stopActive ? 1.0 : 0.0;
  double _startPress = 0;
  double _stopPress = 0;

  bool get _startActive =>
      _checkingEula ||
      widget.server.phase == ServerPhase.starting ||
      widget.server.isTestingRuntime;

  bool get _stopActive =>
      widget.server.phase.isOnline ||
      widget.server.phase == ServerPhase.stopping;

  bool get _canStart =>
      widget.enabled && !widget.server.isBusy && widget.server.phase.canStart;

  Future<void> _start() async {
    if (_checkingEula || !_canStart) return;

    final BifrostServer server = widget.server;
    final ServerManagerService manager = widget.serverManager;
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

    if (mounted && widget.server.path == server.path && _canStart) {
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
    final BifrostServer server = widget.server;
    final ServerPhase phase = server.phase;
    final bool ready = widget.enabled && !server.isBusy && !_checkingEula;
    final double startProgress = reduceMotion
        ? (_startActive ? 1.0 : 0.0)
        : _startProgress;
    final double stopProgress = reduceMotion
        ? (_stopActive ? 1.0 : 0.0)
        : _stopProgress;
    // Move only the shared edge. The pressed button borrows up to 20%
    // of its resting width, with room for the release spring to rebound.
    final double startShare =
        (1 + startProgress) / (2 + startProgress + stopProgress);
    final double shift = reduceMotion
        ? 0
        : 0.20 * (_startPress * startShare - _stopPress * (1 - startShare));

    return Row(
      children: <Widget>[
        Expanded(
          child: ExpressiveButtonRow(
            spacing: 4,
            minimumWidth: 48,
            weights: <double>[startShare + shift, 1 - startShare - shift],
            children: <Widget>[
              MaterialExpressiveButton(
                onPressed: ready && phase.canStart ? _start : null,
                icon: const Icon(Icons.rocket_launch_rounded),
                label: Text(context.strings.start),
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                pressedBackgroundColor: colors.primaryContainer,
                pressedForegroundColor: colors.onPrimaryContainer,
                expanded: true,
                isActive: _startActive,
                hideLabelWhenInactive: true,
                onWidthPressChanged: (double progress) =>
                    setState(() => _startPress = progress),
                onActiveProgressChanged: (double progress) =>
                    setState(() => _startProgress = progress),
              ),
              MaterialExpressiveButton(
                onPressed: ready && phase.canStop
                    ? () => _showResult(widget.serverManager.stopServer(server))
                    : null,
                icon: const Icon(Icons.stop_circle_rounded),
                label: Text(context.strings.stop),
                backgroundColor: colors.errorContainer,
                foregroundColor: colors.onErrorContainer,
                pressedBackgroundColor: colors.error,
                pressedForegroundColor: colors.onError,
                expanded: true,
                isActive: _stopActive,
                hideLabelWhenInactive: true,
                onWidthPressChanged: (double progress) =>
                    setState(() => _stopPress = progress),
                onActiveProgressChanged: (double progress) =>
                    setState(() => _stopProgress = progress),
              ),
            ],
          ),
        ),
        if (widget.showRestart) ...<Widget>[
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: context.strings.restart,
            onPressed: ready && phase.canRestart
                ? () => _showResult(widget.serverManager.restartServer(server))
                : null,
            icon: const Icon(Icons.restart_alt_rounded),
            style: IconButton.styleFrom(
              minimumSize: const Size(48, 48),
              animationDuration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              splashFactory: reduceMotion ? NoSplash.splashFactory : null,
            ),
          ),
        ],
        for (final Widget action in widget.trailingActions) ...<Widget>[
          const SizedBox(width: 8),
          action,
        ],
      ],
    );
  }
}
