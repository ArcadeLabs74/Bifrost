part of '../server_page.dart';

class _OnlineAvatars extends StatefulWidget {
  const _OnlineAvatars({super.key, required this.players});

  final List<String> players;

  @override
  State<_OnlineAvatars> createState() => _OnlineAvatarsState();
}

class _OnlineAvatarsState extends State<_OnlineAvatars> {
  late List<String> _orderedPlayers;
  int _arrivalCount = 0;
  int _animationKey = 0;

  @override
  void initState() {
    super.initState();
    _orderedPlayers = widget.players;
  }

  @override
  void didUpdateWidget(_OnlineAvatars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (listEquals(widget.players, oldWidget.players)) return;

    final Set<String> previous = oldWidget.players.toSet();
    final Set<String> current = widget.players.toSet();
    final List<String> arrivals = widget.players
        .where((String player) => !previous.contains(player))
        .toList();
    _orderedPlayers = <String>[
      ...arrivals,
      ..._orderedPlayers.where(current.contains),
    ];
    _arrivalCount = arrivals.length;
    if (arrivals.isNotEmpty) _animationKey++;
  }

  @override
  Widget build(BuildContext context) {
    if (_orderedPlayers.isEmpty) return const SizedBox.shrink();

    const int maxAvatars = 5;
    final ColorScheme colors = Theme.of(context).colorScheme;
    final List<Widget> avatars = <Widget>[
      for (final String player in _orderedPlayers.take(maxAvatars))
        Tooltip(
          message: player,
          child: CircleAvatar(
            radius: 15,
            backgroundColor: colors.secondaryContainer,
            foregroundColor: colors.onSecondaryContainer,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                player.substring(0, math.min(2, player.length)).toUpperCase(),
              ),
            ),
          ),
        ),
      if (_orderedPlayers.length > maxAvatars)
        Tooltip(
          message: _orderedPlayers.skip(maxAvatars).join(', '),
          child: CircleAvatar(
            radius: 15,
            backgroundColor: colors.surfaceContainerHigh,
            foregroundColor: colors.onSurface,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('+${_orderedPlayers.length - maxAvatars}'),
            ),
          ),
        ),
    ];

    Widget row(double progress) {
      final double direction = Directionality.of(context) == TextDirection.ltr
          ? 1
          : -1;
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          for (int index = 0; index < avatars.length; index++)
            if (index < _arrivalCount)
              Transform.scale(
                scale: 0.60 + progress * 0.40,
                child: avatars[index],
              )
            else
              Transform.translate(
                offset: Offset(
                  direction *
                      math.sin(progress * math.pi) *
                      7 /
                      (index - _arrivalCount + 1),
                  0,
                ),
                child: avatars[index],
              ),
        ],
      );
    }

    final bool animate =
        _arrivalCount > 0 &&
        !AppSettings.disableAnimations &&
        !MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: animate
          ? TweenAnimationBuilder<double>(
              key: ValueKey<int>(_animationKey),
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 350),
              curve: ExpressiveMotion.fastSpatial,
              builder: (BuildContext context, double progress, Widget? child) =>
                  row(progress),
            )
          : Wrap(spacing: 6, runSpacing: 6, children: avatars),
    );
  }
}
