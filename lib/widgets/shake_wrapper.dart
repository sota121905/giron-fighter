import 'dart:math' as math;

import 'package:flutter/material.dart';

/// [trigger] が変わるたびに子を揺らす。
class ShakeWrapper extends StatefulWidget {
  const ShakeWrapper({
    super.key,
    required this.trigger,
    required this.child,
    this.intensity = 10,
  });

  final Object? trigger;
  final double intensity;
  final Widget child;

  @override
  State<ShakeWrapper> createState() => _ShakeWrapperState();
}

class _ShakeWrapperState extends State<ShakeWrapper> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(ShakeWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger && widget.trigger != null && widget.intensity > 0) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) {
        final t = _c.value;
        final decay = 1 - t;
        final dx = math.sin(t * math.pi * 10) * widget.intensity * decay;
        final dy = math.cos(t * math.pi * 8) * widget.intensity * 0.5 * decay;
        return Transform.translate(offset: Offset(dx, dy), child: child);
      },
    );
  }
}
