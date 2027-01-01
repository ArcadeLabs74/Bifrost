import 'package:bifrost/l10n/strings.dart';
import 'package:bifrost/components/expressive_motion.dart';
import 'package:bifrost/components/material_compat.dart';
import 'package:bifrost/models/server_phase.dart';
import 'package:bifrost/utils/settings_repository.dart';

class ServerStatusBadge extends StatefulWidget {
  const ServerStatusBadge({
    super.key,
    required this.phase,
    this.hasReportedWorldLoading = false,
  });

  final ServerPhase phase;
  final bool hasReportedWorldLoading;

  @override
  State<ServerStatusBadge> createState() => _ServerStatusBadgeState();
}

class _ServerStatusBadgeState extends State<ServerStatusBadge> {
  bool _landed = false;

  @override
  void didUpdateWidget(ServerStatusBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.phase != oldWidget.phase) {
      _landed =
          oldWidget.phase == ServerPhase.stopping &&
          widget.phase == ServerPhase.stopped;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final ServerPhase phase = widget.phase;
    final bool starting = phase == ServerPhase.starting;
    final bool reduceMotion =
        AppSettings.disableAnimations ||
        MediaQuery.disableAnimationsOf(context);
    final Duration spatial = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 350);
    final Duration effects = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final int litTiles = widget.hasReportedWorldLoading ? 2 : 1;
    final Color onlineGreen = theme.brightness == Brightness.dark
        ? Colors.green.shade300
        : Colors.green.shade800;
    final Color markColor = switch (phase) {
      ServerPhase.running => onlineGreen,
      ServerPhase.stopping || ServerPhase.error => colors.error,
      _ => colors.outline,
    };
    final String? milestone = starting
        ? (widget.hasReportedWorldLoading
              ? context.strings.loadingWorld
              : context.strings.preparing)
        : null;
    final Widget mark = SizedBox(
      width: 26,
      height: 12,
      child: Stack(
        children: <Widget>[
          for (int index = 0; index < 3; index++)
            AnimatedAlign(
              alignment: starting
                  ? Alignment((index - 1) * 0.9, 0)
                  : Alignment.center,
              duration: spatial,
              curve: ExpressiveMotion.fastSpatial,
              child: AnimatedContainer(
                duration: effects,
                curve: ExpressiveMotion.defaultEffects,
                width: starting ? 6 : (phase == ServerPhase.stopping ? 5 : 9),
                height: starting ? 6 : (phase == ServerPhase.stopping ? 5 : 9),
                decoration: BoxDecoration(
                  color: starting
                      ? (index < litTiles
                            ? colors.primary
                            : colors.outlineVariant)
                      : markColor,
                  borderRadius: BorderRadius.circular(starting ? 1.5 : 5),
                ),
              ),
            ),
        ],
      ),
    );
    final Widget badge = AnimatedContainer(
      duration: effects,
      curve: ExpressiveMotion.defaultEffects,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: phase.isOnline
            ? Color.alphaBlend(
                onlineGreen.withValues(alpha: 0.16),
                colors.surfaceContainerHigh,
              )
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          mark,
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              context.phaseLabel(phase),
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: phase.isOnline
                    ? colors.onSurface
                    : colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
    return Semantics(
      label: context.strings.statusText(milestone ?? context.phaseLabel(phase)),
      liveRegion: true,
      excludeSemantics: true,
      child: Tooltip(
        message: milestone ?? context.phaseLabel(phase),
        child: _landed && !reduceMotion
            ? TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0.82, end: 1),
                duration: spatial,
                curve: ExpressiveMotion.fastSpatial,
                child: badge,
                builder: (BuildContext context, double scale, Widget? child) =>
                    Transform.scale(scale: scale, child: child),
              )
            : badge,
      ),
    );
  }
}
