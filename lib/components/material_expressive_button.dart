import 'package:bifrost/components/expressive_motion.dart';
import 'package:bifrost/utils/settings_repository.dart';
import 'package:bifrost/components/material_compat.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' show Springs;

class MaterialExpressiveButton extends StatefulWidget {
  const MaterialExpressiveButton({
    super.key,
    required this.icon,
    this.label,
    this.onPressed,
    this.tooltip,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.pressedBackgroundColor,
    required this.pressedForegroundColor,
    this.expanded = false,
    this.isActive = false,
    this.siblingDirection = 0.0,
    this.hideLabelWhenInactive = false,
    this.onPressStateChanged,
    this.onWidthPressChanged,
    this.onActiveProgressChanged,
    this.borderRadiusBuilder,
  });

  final Widget icon;
  final Widget? label;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color pressedBackgroundColor;
  final Color pressedForegroundColor;
  final bool expanded;
  final bool isActive;
  final double siblingDirection;
  final bool hideLabelWhenInactive;
  final ValueChanged<bool>? onPressStateChanged;

  /// When supplied, the parent animates width instead of scaling this button.
  final ValueChanged<double>? onWidthPressChanged;
  final ValueChanged<double>? onActiveProgressChanged;
  final BorderRadiusGeometry Function(double radius)? borderRadiusBuilder;

  @override
  State<MaterialExpressiveButton> createState() =>
      _MaterialExpressiveButtonState();
}

class _MaterialExpressiveButtonState extends State<MaterialExpressiveButton>
    with TickerProviderStateMixin {
  late final AnimationController _pressController;
  late final AnimationController _activeController;
  late final AnimationController _siblingController;

  bool _isPressed = false;
  int? _widthPointer;
  bool _isFocused = false;
  bool _reduceMotion = false;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController.unbounded(vsync: this)
      ..addListener(() {
        _update();
        if (!_syncing) widget.onWidthPressChanged?.call(_pressController.value);
      });
    _activeController = AnimationController.unbounded(
      vsync: this,
      value: widget.isActive ? 1.0 : 0.0,
    )..addListener(_updateActive);
    _siblingController = AnimationController.unbounded(
      vsync: this,
      value: widget.siblingDirection,
    )..addListener(_update);
  }

  void _update() {
    if (!_syncing) setState(() {});
  }

  void _updateActive() {
    _update();
    if (!_syncing) {
      widget.onActiveProgressChanged?.call(
        _activeController.value.clamp(0.0, 1.0),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotionPreference();
  }

  void _syncMotionPreference() {
    final bool reduceMotion =
        AppSettings.disableAnimations ||
        MediaQuery.disableAnimationsOf(context);
    if (reduceMotion && !_reduceMotion) {
      _syncing = true;
      _pressController.value = _isPressed ? 1.0 : 0.0;
      _activeController.value = widget.isActive ? 1.0 : 0.0;
      _siblingController.value = 0.0;
      _syncing = false;
      _reportSettledActive();
    }
    _reduceMotion = reduceMotion;
  }

  void _reportSettledActive() {
    // didUpdateWidget can run during the parent's build; don't notify it
    // synchronously when a spring is skipped.
    if (widget.onActiveProgressChanged == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reduceMotion) {
        widget.onActiveProgressChanged?.call(_activeController.value);
        widget.onWidthPressChanged?.call(0);
      }
    });
  }

  @override
  void didUpdateWidget(MaterialExpressiveButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotionPreference();
    if (oldWidget.isActive != widget.isActive) {
      final double target = widget.isActive ? 1.0 : 0.0;
      if (_reduceMotion) {
        _syncing = true;
        _activeController.value = target;
        _syncing = false;
        _reportSettledActive();
      } else {
        _springTo(_activeController, target, Springs.standardDefaultSpatial);
      }
    }
    if (!_reduceMotion &&
        oldWidget.siblingDirection != widget.siblingDirection) {
      _springTo(
        _siblingController,
        widget.siblingDirection,
        Springs.standardFastSpatial,
      );
    }
    if (oldWidget.onPressed != null && widget.onPressed == null && _isPressed) {
      _isPressed = false;
      _animatePressTo(0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_isPressed) widget.onPressStateChanged?.call(false);
      });
    }
  }

  @override
  void dispose() {
    _pressController.dispose();
    _activeController.dispose();
    _siblingController.dispose();
    super.dispose();
  }

  void _springTo(
    AnimationController controller,
    double target,
    SpringDescription spring,
  ) {
    controller.animateWith(
      SpringSimulation(
        spring,
        controller.value,
        target,
        controller.velocity,
        snapToEnd: true,
      ),
    );
  }

  void _animatePressTo(double target) {
    if (_reduceMotion) {
      _syncing = true;
      _pressController.value = target;
      _syncing = false;
      return;
    }
    if (widget.onWidthPressChanged != null) {
      // A quick tap can end before the first animation frame.
      final double velocity = target == 0 && _pressController.value < 0.2
          ? 65.0
          : _pressController.velocity;
      _pressController.animateWith(
        SpringSimulation(
          SpringDescription.withDampingRatio(
            mass: 1,
            stiffness: 800,
            ratio: 0.66,
          ),
          _pressController.value,
          target,
          velocity,
          snapToEnd: true,
        ),
      );
      return;
    }
    _springTo(
      _pressController,
      target,
      target == 1 ? Springs.standardFastSpatial : Springs.expressiveFastSpatial,
    );
  }

  void _handleTapDown(TapDownDetails details) {
    HapticFeedback.lightImpact();
    setState(() => _isPressed = true);
    if (!_reduceMotion) widget.onPressStateChanged?.call(true);
    if (widget.onWidthPressChanged == null) _animatePressTo(1.0);
  }

  void _handleTapUp(TapUpDetails details) {
    _releasePress();
  }

  void _handleTapCancel() {
    _releasePress();
  }

  void _releasePress() {
    if (!_isPressed) return;
    setState(() => _isPressed = false);
    widget.onPressStateChanged?.call(false);
    if (widget.onWidthPressChanged == null) _animatePressTo(0.0);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final bool isEnabled = widget.onPressed != null;

    final Color currentBgColor = !isEnabled
        ? colors.onSurface.withValues(alpha: 0.12)
        : (_isPressed ? widget.pressedBackgroundColor : widget.backgroundColor);

    final Color currentFgColor = !isEnabled
        ? colors.onSurface.withValues(alpha: 0.38)
        : (_isPressed ? widget.pressedForegroundColor : widget.foregroundColor);

    final Duration colorAnimationDuration = _reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final Curve colorAnimationCurve = ExpressiveMotion.fastEffects;

    // Scale calculation: idle = 1.0, pressed = 0.94, sibling pressed = 0.96
    final double scale = _reduceMotion || widget.onWidthPressChanged != null
        ? 1.0
        : 1.0 -
              (_pressController.value * 0.06) -
              (_siblingController.value.abs() * 0.04);

    // Border radius calculation: idle = 12.0, active/pressed = 28.0 (pill shape)
    // Sibling press adds a subtle roundness increase (up to 18.0)
    final double radiusProgress =
        (_activeController.value +
                (widget.onWidthPressChanged == null
                    ? _pressController.value
                    : 0.0))
            .clamp(0.0, 1.0);
    final double radius =
        12.0 + (radiusProgress * 16.0) + (_siblingController.value.abs() * 6.0);

    // Horizontal translation: shift away from pressed sibling (12 pixels max)
    final double translationX = _siblingController.value * 12.0;

    final double activeProgress = _activeController.value.clamp(0.0, 1.0);
    final double horizontalPadding = widget.label != null
        ? (widget.hideLabelWhenInactive ? 10.0 + (activeProgress * 6.0) : 16.0)
        : 10.0;

    final Widget? animatedLabel;
    if (widget.label != null) {
      if (widget.hideLabelWhenInactive) {
        animatedLabel = ClipRect(
          child: Align(
            alignment: Alignment.centerLeft,
            heightFactor: 1.0,
            widthFactor: activeProgress,
            child: Opacity(
              opacity: activeProgress,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                child: Padding(
                  padding: const EdgeInsets.only(left: 8.0),
                  child: widget.label!,
                ),
              ),
            ),
          ),
        );
      } else {
        animatedLabel = Padding(
          padding: const EdgeInsets.only(left: 8.0),
          child: widget.label!,
        );
      }
    } else {
      animatedLabel = null;
    }

    final Widget buttonContent = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          widget.icon,
          if (animatedLabel != null) animatedLabel,
        ],
      ),
    );

    Widget result = Transform.translate(
      offset: Offset(translationX, 0.0),
      child: Transform.scale(
        scale: scale,
        child: AnimatedContainer(
          duration: colorAnimationDuration,
          curve: colorAnimationCurve,
          width: widget.expanded ? double.infinity : null,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: currentBgColor,
            borderRadius: widget.borderRadiusBuilder != null
                ? widget.borderRadiusBuilder!(radius)
                : BorderRadius.circular(radius.clamp(0.0, double.infinity)),
            boxShadow: _isFocused
                ? <BoxShadow>[
                    BoxShadow(
                      color: colors.primary.withValues(alpha: 0.4),
                      blurRadius: 8.0,
                      spreadRadius: 2.0,
                    ),
                  ]
                : null,
          ),
          child: TweenAnimationBuilder<Color?>(
            duration: colorAnimationDuration,
            curve: colorAnimationCurve,
            tween: ColorTween(end: currentFgColor),
            builder:
                (BuildContext context, Color? animatedFgColor, Widget? child) {
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: widget.onPressed,
                      onTapDown: isEnabled ? _handleTapDown : null,
                      onTapCancel: isEnabled ? _handleTapCancel : null,
                      onTapUp: isEnabled ? _handleTapUp : null,
                      onFocusChange: (bool focused) {
                        setState(() {
                          _isFocused = focused;
                        });
                      },
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: horizontalPadding,
                          vertical: 10,
                        ),
                        child: IconTheme(
                          data: IconThemeData(
                            color: animatedFgColor,
                            size: widget.label != null ? 18 : 20,
                          ),
                          child: DefaultTextStyle(
                            style: theme.textTheme.labelLarge!.copyWith(
                              color: animatedFgColor,
                              fontWeight: FontWeight.w600,
                              overflow: TextOverflow.ellipsis,
                            ),
                            maxLines: 1,
                            child: buttonContent,
                          ),
                        ),
                      ),
                    ),
                  );
                },
          ),
        ),
      ),
    );

    // Material's 48 × 48 dp minimum touch target, without changing the
    // button's visible size: the button is centred in a 48 dp box and taps
    // in the margin also press it. Taps on the button itself still go to its
    // InkWell (the innermost recogniser wins the gesture arena).
    result = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: isEnabled ? widget.onPressed : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Center(widthFactor: 1, heightFactor: 1, child: result),
      ),
    );

    if (widget.onWidthPressChanged != null) {
      // Respond immediately while InkWell still decides whether to fire a tap.
      void release(PointerEvent event) {
        if (_widthPointer != event.pointer) return;
        _widthPointer = null;
        _animatePressTo(0);
      }

      result = Listener(
        onPointerDown: (event) {
          if (!isEnabled || _widthPointer != null || event.buttons != 1) return;
          _widthPointer = event.pointer;
          _animatePressTo(1);
        },
        onPointerUp: release,
        onPointerCancel: release,
        child: result,
      );
    }

    if (widget.tooltip != null) {
      result = Tooltip(message: widget.tooltip!, child: result);
    }

    final String? semanticsLabel =
        widget.tooltip ??
        (widget.label is Text ? (widget.label as Text).data : null);

    result = Semantics(
      button: true,
      enabled: isEnabled,
      label: semanticsLabel,
      child: result,
    );

    return result;
  }
}

class ExpressiveButtonRow extends StatelessWidget {
  const ExpressiveButtonRow({
    super.key,
    required this.children,
    required this.weights,
    this.spacing = 8.0,
    this.minimumWidth = 0,
  });

  final List<Widget> children;
  final List<double> weights;
  final double spacing;
  final double minimumWidth;

  @override
  Widget build(BuildContext context) {
    assert(
      children.length == weights.length,
      'Children and weights lists must be of the same length.',
    );
    if (children.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double totalSpacing = spacing * (children.length - 1);
        final double availableWidth = (constraints.maxWidth - totalSpacing)
            .clamp(0.0, double.infinity);
        final double totalWeight = weights.reduce(
          (double a, double b) => a + b,
        );

        final List<Widget> positionedChildren = <Widget>[];
        for (int i = 0; i < children.length; i++) {
          final double weight = weights[i];
          double width = totalWeight > 0
              ? (weight / totalWeight) * availableWidth
              : availableWidth / children.length;

          if (children.length == 2 && minimumWidth > 0) {
            final double floor = minimumWidth.clamp(0.0, availableWidth / 2);
            width = width.clamp(floor, availableWidth - floor);
          }
          positionedChildren.add(SizedBox(width: width, child: children[i]));
          if (i < children.length - 1) {
            positionedChildren.add(SizedBox(width: spacing));
          }
        }

        return Row(
          mainAxisSize: MainAxisSize.max,
          children: positionedChildren,
        );
      },
    );
  }
}
