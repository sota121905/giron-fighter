import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 夕暮れの街並みと床のステージ背景（図形だけで描くオリジナル）。
class StageBackground extends StatelessWidget {
  const StageBackground({super.key});

  @override
  Widget build(BuildContext context) => const RepaintBoundary(
        child: CustomPaint(painter: _StagePainter(), size: Size.infinite),
      );
}

class _StagePainter extends CustomPainter {
  const _StagePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final horizon = h * 0.62;

    // 空
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, horizon),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A0B3D), Color(0xFF6B1F5C), Color(0xFFE8673A)],
          stops: [0, 0.6, 1],
        ).createShader(Rect.fromLTWH(0, 0, w, horizon)),
    );

    // 太陽
    canvas.drawCircle(
      Offset(w * 0.5, horizon - h * 0.04),
      h * 0.12,
      Paint()
        ..shader = const RadialGradient(colors: [Color(0xFFFFD27A), Color(0x00FF8A3D)])
            .createShader(Rect.fromCircle(center: Offset(w * 0.5, horizon - h * 0.04), radius: h * 0.2)),
    );

    // 遠くのビル（2層）
    final rnd = math.Random(7);
    for (final layer in [
      (color: const Color(0xFF3A1640), maxH: 0.28, minW: 0.04),
      (color: const Color(0xFF220C2B), maxH: 0.2, minW: 0.06),
    ]) {
      var x = 0.0;
      final p = Paint()..color = layer.color;
      while (x < w) {
        final bw = w * (layer.minW + rnd.nextDouble() * 0.05);
        final bh = h * (0.06 + rnd.nextDouble() * layer.maxH);
        canvas.drawRect(Rect.fromLTWH(x, horizon - bh, bw + 1, bh), p);
        // 窓明かり
        if (layer.maxH < 0.25) {
          final win = Paint()..color = const Color(0x55FFD27A);
          for (var wy = horizon - bh + 8; wy < horizon - 6; wy += 12) {
            for (var wx = x + 5; wx < x + bw - 5; wx += 10) {
              if (rnd.nextDouble() < 0.35) canvas.drawRect(Rect.fromLTWH(wx, wy, 4, 5), win);
            }
          }
        }
        x += bw;
      }
    }

    // 床
    final floorRect = Rect.fromLTWH(0, horizon, w, h - horizon);
    canvas.drawRect(
      floorRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF4A2A1E), Color(0xFF1E100B)],
        ).createShader(floorRect),
    );
    // 遠近感のある床の線
    final line = Paint()
      ..color = const Color(0x33FFC48A)
      ..strokeWidth = 1.5;
    for (var i = -10; i <= 10; i++) {
      canvas.drawLine(Offset(w / 2 + i * w * 0.03, horizon), Offset(w / 2 + i * w * 0.25, h), line);
    }
    for (var i = 1; i <= 6; i++) {
      final y = horizon + (h - horizon) * math.pow(i / 6, 1.8);
      canvas.drawLine(Offset(0, y), Offset(w, y), line);
    }
    // 地平線のハイライト
    canvas.drawLine(
        Offset(0, horizon),
        Offset(w, horizon),
        Paint()
          ..color = const Color(0x88FFB37A)
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
