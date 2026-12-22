import 'package:bifrost/Components/material_compat.dart';
import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart' show Springs;

/// A [Curve] backed by a Flutter [SpringSimulation] so curve-based APIs
/// (`AnimatedScale`, `AnimatedContainer`, `AnimatedSize`, `Interval`,
/// `CurveTween`, `CurvedRectTween`, `ScrollController.animateTo`) follow
/// Google's official Material 3 Expressive spring tokens.
class ExpressiveSpringCurve extends Curve {
  ExpressiveSpringCurve(
    this.spring, {
    required this.duration,
  }) : assert(duration > Duration.zero),
       _durationSeconds =
           duration.inMicroseconds / Duration.microsecondsPerSecond,
       _simulation = SpringSimulation(
         spring,
         0.0,
         1.0,
         0.0,
         snapToEnd: true,
       );

  final SpringDescription spring;
  final Duration duration;
  final double _durationSeconds;
  final SpringSimulation _simulation;

  @override
  double transformInternal(double t) {
    return _simulation.x(t * _durationSeconds);
  }
}

/// Shared Material 3 Expressive motion curves derived from `material_ui`
/// [Springs] tokens.
///
/// Spatial springs may overshoot and are intended for movement, scale, and
/// shape bounds. Effects springs are critically damped (zero overshoot) and
/// are safe for opacity, color, container borders/shadows, and collapsing
/// sizes or scroll offsets.
class ExpressiveMotion {
  const ExpressiveMotion._();

  static final Curve fastSpatial = ExpressiveSpringCurve(
    Springs.expressiveFastSpatial,
    duration: const Duration(milliseconds: 350),
  );

  static final Curve defaultSpatial = ExpressiveSpringCurve(
    Springs.expressiveDefaultSpatial,
    duration: const Duration(milliseconds: 400),
  );

  static final Curve slowSpatial = ExpressiveSpringCurve(
    Springs.expressiveSlowSpatial,
    duration: const Duration(milliseconds: 550),
  );

  static final Curve fastEffects = ExpressiveSpringCurve(
    Springs.expressiveFastEffects,
    duration: const Duration(milliseconds: 150),
  );

  static final Curve defaultEffects = ExpressiveSpringCurve(
    Springs.expressiveDefaultEffects,
    duration: const Duration(milliseconds: 200),
  );

  static final Curve slowEffects = ExpressiveSpringCurve(
    Springs.expressiveSlowEffects,
    duration: const Duration(milliseconds: 300),
  );
}
