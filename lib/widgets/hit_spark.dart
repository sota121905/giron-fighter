import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 被弾したファイターの上に出る放射状のヒットエフェクト。
class HitSpark extends StatefulWidget {
  const HitSpark({super.key, required this.trigger, required this.color, this.power = 1});

  final Object? trigger;
  final Color color;

  /// 0〜1。大きいほど派手。
  final double power;

  @override
  State<HitSpark> createState() => _HitSparkState();
}

class _HitSparkState extends State<HitSpark> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  int _seed = 0;

  @override
  void didUpdateWidget(HitSpark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger && widget.trigger != null) {
      _seed++;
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
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => _c.isAnimating
            ? CustomPaint(
                size: Size.infinite,
                painter: _SparkPainter(_c.value, widget.color, widget.power, _seed),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.t, this.color, this.power, this.seed);

  final double t;
  final Color color;
  final double power;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.4);
    final r = size.shortestSide * (0.15 + 0.35 * power);
    final fade = (1 - t).clamp(0.0, 1.0);
    final rnd = math.Random(seed);

    // 光の輪
    canvas.drawCircle(
      center,
      r * Curves.easeOut.transform(t),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8 * fade
        ..color = Colors.white.withOpacity(fade),
    );

    // 放射状の線
    final lines = 10 + (power * 8).round();
    final linePaint = Paint()
      ..strokeCap = StrokeCap.round
      ..color = color.withOpacity(fade);
    for (var i = 0; i < lines; i++) {
      final a = (i / lines) * 2 * math.pi + rnd.nextDouble() * 0.4;
      final len = r * (0.6 + rnd.nextDouble() * 0.8);
      final start = len * Curves.easeOut.transform(t) * 0.5;
      final end = len * Curves.easeOut.transform(t);
      linePaint.strokeWidth = (4 + rnd.nextDouble() * 6) * fade;
      canvas.drawLine(
        center + Offset(math.cos(a), math.sin(a)) * start,
        center + Offset(math.cos(a), math.sin(a)) * end,
        linePaint,
      );
    }

    // 最初の一瞬だけ中心を白く光らせる
    if (t < 0.25) {
      canvas.drawCircle(center, r * 0.4, Paint()..color = Colors.white.withOpacity(1 - t * 4));
    }
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.t != t || old.seed != seed;
}
