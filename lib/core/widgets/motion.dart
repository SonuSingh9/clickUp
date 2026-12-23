import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Fades and slides its child in once, after an optional delay. Use [index] for staggered lists.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.delay = Duration.zero,
    this.step = const Duration(milliseconds: 45),
    this.offset = const Offset(0, 14),
    this.duration = AppMotion.slow,
    this.maxStaggered = 12,
  });

  final Widget child;
  final int index;
  final Duration delay;
  final Duration step;
  final Offset offset;
  final Duration duration;

  /// Items past this index appear together, so long lists don't take ages to fill in.
  final int maxStaggered;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.duration);
  late final _curve = CurvedAnimation(parent: _c, curve: AppMotion.emphasized);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final wait = widget.delay + widget.step * widget.index.clamp(0, widget.maxStaggered);
    if (wait == Duration.zero) {
      _c.forward();
    } else {
      _timer = Timer(wait, _c.forward);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _timer?.cancel();
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _curve.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) {
        final t = _curve.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: widget.offset * (1 - t), child: child),
        );
      },
    );
  }
}

/// Lifts and scales slightly on hover, presses down on tap. Wrap any tappable card.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.hoverLift = 3, this.pressScale = 0.97, this.borderRadius});

  final Widget child;
  final VoidCallback? onTap;
  final double hoverLift;
  final double pressScale;
  final BorderRadius? borderRadius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final scale = _down ? widget.pressScale : 1.0;
    final lift = _hover && !_down ? -widget.hoverLift : 0.0;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = _down = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, lift, 0)..scaleByDouble(scale, scale, 1, 1),
          transformAlignment: Alignment.center,
          child: widget.child,
        ),
      ),
    );
  }
}

/// A slowly repeating 0→1 animation (for floating illustrations, pulses). Stops when motion is reduced.
mixin LoopingAnimation<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  Duration get loopDuration => const Duration(seconds: 6);
  bool get reverseLoop => true;

  late final AnimationController loop = AnimationController(vsync: this, duration: loopDuration);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      loop
        ..stop()
        ..value = 0.5;
    } else if (!loop.isAnimating) {
      loop.repeat(reverse: reverseLoop);
    }
  }

  @override
  void dispose() {
    loop.dispose();
    super.dispose();
  }
}

/// Animated placeholder used while content loads.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});
  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin, LoopingAnimation {
  @override
  Duration get loopDuration => const Duration(milliseconds: 1400);
  @override
  bool get reverseLoop => false;

  @override
  Widget build(BuildContext context) {
    final base = context.isDark ? const Color(0xFF1E1F31) : const Color(0xFFEDEDF5);
    final glow = context.isDark ? const Color(0xFF2A2B42) : const Color(0xFFF9F9FD);
    return AnimatedBuilder(
      animation: loop,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) {
          final dx = rect.width * (loop.value * 2 - 0.5);
          return LinearGradient(
            colors: [base, glow, base],
            stops: const [0.25, 0.5, 0.75],
            transform: _SlideGradient(dx),
          ).createShader(rect);
        },
        child: child,
      ),
    );
  }
}

class _SlideGradient extends GradientTransform {
  const _SlideGradient(this.dx);
  final double dx;
  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) => Matrix4.translationValues(dx, 0, 0);
}

/// A rounded grey block, used inside [Shimmer] to sketch loading layouts.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = 14, this.radius = 8});
  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radius)),
      );
}

/// Primary call-to-action with the brand gradient, a soft glow and a press animation.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = true,
    this.height = 50,
    this.gradient = AppColors.brandGradient,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool expand;
  final double height;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final content = AnimatedSwitcher(
      duration: AppMotion.fast,
      child: loading
          ? const SizedBox.square(key: ValueKey('l'), dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
          : Row(key: const ValueKey('t'), mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, color: Colors.white, size: 19), const SizedBox(width: 8)],
              Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15, letterSpacing: 0.2)),
            ]),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Pressable(
        onTap: enabled ? onPressed : null,
        hoverLift: 2,
        child: AnimatedOpacity(
          duration: AppMotion.fast,
          opacity: onPressed == null ? 0.55 : 1,
          child: Container(
            height: height,
            width: expand ? double.infinity : null,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            alignment: expand ? Alignment.center : null,
            decoration: BoxDecoration(
              gradient: gradient,
              borderRadius: BorderRadius.circular(AppRadii.md + 2),
              boxShadow: [
                BoxShadow(color: AppColors.brand.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 8)),
              ],
            ),
            child: ExcludeSemantics(child: expand ? content : Center(widthFactor: 1, child: content)),
          ),
        ),
      ),
    );
  }
}

/// Text that counts up to [value] the first time it appears.
class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, this.style});
  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => Text('${v.round()}', style: style),
      );
}
