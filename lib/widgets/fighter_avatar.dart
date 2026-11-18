import 'package:flutter/material.dart';

/// 図形だけで描くオリジナルのファイター。[facingRight] で向きを変える。
/// [hitTrigger] が変わるとのけぞる。
class FighterAvatar extends StatefulWidget {
  const FighterAvatar({
    super.key,
    required this.color,
    required this.facingRight,
    required this.hitTrigger,
    this.ko = false,
  });

  final Color color;
  final bool facingRight;
  final Object? hitTrigger;
  final bool ko;

  @override
  State<FighterAvatar> createState() => _FighterAvatarState();
}

class _FighterAvatarState extends State<FighterAvatar> with TickerProviderStateMixin {
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  late final AnimationController _hit = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  @override
  void didUpdateWidget(FighterAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hitTrigger != oldWidget.hitTrigger && widget.hitTrigger != null) {
      _hit.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _idle.dispose();
    _hit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_idle, _hit]),
      builder: (_, __) {
        final hitT = _hit.isAnimating ? 1 - _hit.value : 0.0;
        return CustomPaint(
          painter: _FighterPainter(
            color: widget.color,
            facingRight: widget.facingRight,
            bob: widget.ko ? 0 : _idle.value,
            hit: hitT,
            ko: widget.ko,
          ),
        );
      },
    );
  }
}

class _FighterPainter extends CustomPainter {
  _FighterPainter({
    required this.color,
    required this.facingRight,
    required this.bob,
    required this.hit,
    required this.ko,
  });

  final Color color;
  final bool facingRight;
  final double bob;
  final double hit;
  final bool ko;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    if (!facingRight) canvas.scale(-1, 1);

    // 被弾でのけぞる、KO で倒れる
    canvas.translate(-hit * s * 0.12, bob * s * 0.02);
    canvas.rotate(ko ? -1.2 : -hit * 0.35);

    final body = Paint()..color = color;
    final dark = Paint()..color = Color.lerp(color, Colors.black, 0.45)!;
    final flash = Paint()..color = Colors.white.withOpacity(hit * 0.8);

    // 脚
    final legW = s * 0.07;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-s * 0.13, s * 0.12, legW, s * 0.3),
        Radius.circular(legW / 2),
      ),
      dark,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.06, s * 0.12, legW, s * 0.3),
        Radius.circular(legW / 2),
      ),
      dark,
    );

    // 胴
    final torso = Path()
      ..moveTo(-s * 0.16, -s * 0.18)
      ..lineTo(s * 0.16, -s * 0.18)
      ..lineTo(s * 0.11, s * 0.16)
      ..lineTo(-s * 0.11, s * 0.16)
      ..close();
    canvas.drawPath(torso, body);

    // 頭
    final headC = Offset(0, -s * 0.3);
    canvas.drawCircle(headC, s * 0.11, body);
    // ハチマキ
    canvas.drawRect(
      Rect.fromCenter(center: headC.translate(0, -s * 0.03), width: s * 0.23, height: s * 0.04),
      Paint()..color = Colors.white,
    );
    // 目（構えの方向）
    canvas.drawCircle(headC.translate(s * 0.05, s * 0.01), s * 0.015, Paint()..color = Colors.black);

    // 腕とグローブ（前に構える）
    final arm = Paint()
      ..color = color
      ..strokeWidth = s * 0.06
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(s * 0.1, -s * 0.12), Offset(s * 0.26, -s * 0.16), arm);
    canvas.drawLine(Offset(-s * 0.1, -s * 0.12), Offset(s * 0.16, -s * 0.06), arm);
    final glove = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(s * 0.29, -s * 0.17), s * 0.055, glove);
    canvas.drawCircle(Offset(s * 0.19, -s * 0.06), s * 0.055, glove);

    if (hit > 0) {
      canvas.drawCircle(Offset(0, -s * 0.05), s * 0.32, flash);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FighterPainter old) => old.bob != bob || old.hit != hit || old.ko != ko || old.color != color;
}
