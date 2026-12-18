import 'package:bifrost/Utils/settings_repository.dart';
import 'package:bifrost/Components/material_compat.dart';
import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart' show Springs;

/// A one-shot reveal for static UI, not for live status changes.
class BifrostSpringReveal extends StatefulWidget {
  const BifrostSpringReveal({super.key, required this.child});

  final Widget child;

  @override
  State<BifrostSpringReveal> createState() => _BifrostSpringRevealState();
}

class _BifrostSpringRevealState extends State<BifrostSpringReveal>
    with TickerProviderStateMixin {
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late final AnimationController _opacity = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late final Listenable _motion = Listenable.merge(<Listenable>[
    _position,
    _opacity,
  ]);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppSettings.disableAnimations ||
        MediaQuery.disableAnimationsOf(context)) {
      _started = true;
      _position.value = 1;
      _opacity.value = 1;
    } else if (!_started) {
      _started = true;
      _position.animateWith(
        SpringSimulation(
          Springs.expressiveDefaultSpatial,
          0,
          1,
          0,
          snapToEnd: true,
        ),
      );
      _opacity.animateWith(
        SpringSimulation(
          Springs.standardDefaultEffects,
          0,
          1,
          0,
          snapToEnd: true,
        ),
      );
    }
  }

  @override
  void dispose() {
    _position.dispose();
    _opacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppSettings.disableAnimations ||
        MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _motion,
      child: widget.child,
      builder: (BuildContext context, Widget? child) => Opacity(
        opacity: _opacity.value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - _position.value)),
          child: child,
        ),
      ),
    );
  }
}
