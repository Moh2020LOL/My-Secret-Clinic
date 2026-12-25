/// حركات التطبيق، بدون حزم خارجية.
/// تتوقف كلها إذا طلب المستخدم من الجهاز تقليل الحركة.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

Duration motion(BuildContext context, int ms) =>
    reduceMotion(context) ? Duration.zero : Duration(milliseconds: ms);

/// ظهور متدرج: يصعد العنصر ويتلاشى للداخل، وكل [index] يتأخر قليلاً.
class Appear extends StatefulWidget {
  const Appear({super.key, this.index = 0, required this.child});
  final int index;
  final Widget child;
  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  late final int _delay = math.min(widget.index, 8) * 70;
  late final _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _delay + 450),
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Interval(_delay / (_delay + 450), 1, curve: Curves.easeOutCubic),
  );
  late final _slide = Tween(
    begin: const Offset(0, 0.08),
    end: Offset.zero,
  ).animate(_curve);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else if (!_started) {
      _controller.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: SlideTransition(position: _slide, child: widget.child),
  );
}

/// رقم يعدّ من قيمته السابقة إلى الجديدة.
class CountUp extends StatelessWidget {
  const CountUp({
    super.key,
    required this.value,
    required this.format,
    this.style,
  });
  final double value;
  final String Function(double) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value),
    duration: motion(context, 900),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => Text(format(v), style: style),
  );
}

/// ينكمش قليلاً عند اللمس.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child});
  final Widget child;
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) => setState(() => _down = down);

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down ? 0.95 : 1,
      duration: motion(context, 120),
      child: widget.child,
    ),
  );
}

/// نقطة تنبض: تشير إلى «الآن».
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, required this.color});
  final Color color;
  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _controller.value = 0;
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: widget.color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: widget.color.withValues(alpha: 1 - _controller.value),
              spreadRadius: 8 * _controller.value,
            ),
          ],
        ),
      ),
    ),
  );
}

/// انتقال الصفحات: تلاشي مع انزلاق خفيف.
class SoftPageTransitions extends PageTransitionsBuilder {
  const SoftPageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reduceMotion(context)) return child;
    final curve = CurveTween(curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: animation.drive(curve),
      child: SlideTransition(
        position: animation.drive(
          Tween(begin: const Offset(0, 0.06), end: Offset.zero).chain(curve),
        ),
        child: child,
      ),
    );
  }
}
