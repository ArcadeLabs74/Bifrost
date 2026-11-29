part of '../server_page.dart';

class _ServerControlRow extends StatefulWidget {
  const _ServerControlRow({
    required this.server,
    required this.serverManager,
  });

  final BifrostServer server;
  final ServerManagerService serverManager;

  @override
  State<_ServerControlRow> createState() => _ServerControlRowState();
}

class _ServerControlRowState extends State<_ServerControlRow> {
  int? _pressedButtonIndex;
  late final List<double> _activeProgresses;

  @override
  void initState() {
    super.initState();
    _activeProgresses = <double>[
      widget.server.isBusy && !widget.server.isOnline ? 1.0 : 0.0,
      widget.server.isOnline ? 1.0 : 0.0,
      0.0,
    ];
  }

  @override
  void didUpdateWidget(_ServerControlRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _activeProgresses[0] = widget.server.isBusy && !widget.server.isOnline ? 1.0 : 0.0;
    _activeProgresses[1] = widget.server.isOnline ? 1.0 : 0.0;
  }

  Future<void> _startServer(BuildContext context, BifrostServer server) async {
    final bool eulaAccepted = await widget.serverManager.isEulaAccepted(server);
    if (!context.mounted) {
      return;
    }

    if (!eulaAccepted) {
      final bool accepted = await showEulaWindow(context) ?? false;
      if (!context.mounted || !accepted) {
        return;
      }

      final ActionResult eula = await widget.serverManager.acceptEula(server);
      if (!context.mounted) {
        return;
      }
      if (eula is ActionFailure) {
        showActionResult(context, eula);
        return;
      }
    }

    widget.serverManager.startServer(server);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final BifrostServer server = widget.server;

    final bool canStart = !server.isBusy && !server.isOnline;
    final bool canStop = server.isOnline;
    final bool canRestart = server.isOnline && !server.isBusy;

    return ExpressiveButtonRow(
      weights: <double>[
        1.5 + (1.5 * _activeProgresses[0]),
        1.5 + (1.5 * _activeProgresses[1]),
        1.5 + (1.5 * _activeProgresses[2]),
      ],
      children: <Widget>[
        MaterialExpressiveButton(
          onPressed: canStart
              ? () {
                  _startServer(context, server);
                }
              : null,
          icon: const Icon(Icons.rocket_launch_rounded),
          label: const Text('Start'),
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          pressedBackgroundColor: colors.primaryContainer,
          pressedForegroundColor: colors.onPrimaryContainer,
          expanded: true,
          isActive: server.isBusy && !server.isOnline,
          siblingDirection: _pressedButtonIndex == null || _pressedButtonIndex == 0
              ? 0.0
              : (0 < _pressedButtonIndex! ? -1.0 : 1.0),
          hideLabelWhenInactive: true,
          onPressStateChanged: (bool isPressed) {
            setState(() {
              _pressedButtonIndex = isPressed ? 0 : null;
            });
          },
          onActiveProgressChanged: (double progress) {
            setState(() {
              _activeProgresses[0] = progress;
            });
          },
        ),
        MaterialExpressiveButton(
          onPressed: canStop
              ? () {
                  widget.serverManager.stopServer(server);
                }
              : null,
          icon: const Icon(Icons.stop_circle_rounded),
          label: const Text('Stop'),
          backgroundColor: colors.errorContainer,
          foregroundColor: colors.onErrorContainer,
          pressedBackgroundColor: colors.error,
          pressedForegroundColor: colors.onError,
          expanded: true,
          isActive: server.isOnline,
          siblingDirection: _pressedButtonIndex == null || _pressedButtonIndex == 1
              ? 0.0
              : (1 < _pressedButtonIndex! ? -1.0 : 1.0),
          hideLabelWhenInactive: true,
          onPressStateChanged: (bool isPressed) {
            setState(() {
              _pressedButtonIndex = isPressed ? 1 : null;
            });
          },
          onActiveProgressChanged: (double progress) {
            setState(() {
              _activeProgresses[1] = progress;
            });
          },
        ),
        MaterialExpressiveButton(
          onPressed: canRestart
              ? () {
                  widget.serverManager.restartServer(server);
                }
              : null,
          icon: const Icon(Icons.restart_alt_rounded),
          label: const Text('Restart'),
          backgroundColor: colors.secondaryContainer,
          foregroundColor: colors.onSecondaryContainer,
          pressedBackgroundColor: colors.secondary,
          pressedForegroundColor: colors.onSecondary,
          expanded: true,
          isActive: server.phase == ServerPhase.restarting,
          siblingDirection: _pressedButtonIndex == null || _pressedButtonIndex == 2
              ? 0.0
              : (2 < _pressedButtonIndex! ? -1.0 : 1.0),
          hideLabelWhenInactive: true,
          onPressStateChanged: (bool isPressed) {
            setState(() {
              _pressedButtonIndex = isPressed ? 2 : null;
            });
          },
          onActiveProgressChanged: (double progress) {
            setState(() {
              _activeProgresses[2] = progress;
            });
          },
        ),
      ],
    );
  }
}
