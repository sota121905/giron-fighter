import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 図形だけで描くオリジナルのファイター。[facingRight] で向きを変える。
/// [hitTrigger] が変わるとのけぞる。[photo] を渡すと頭がその顔写真になる。
class FighterAvatar extends StatefulWidget {
  const FighterAvatar({
    super.key,
    required this.color,
    required this.facingRight,
    required this.hitTrigger,
    this.ko = false,
    this.photo,
  });

  final Color color;
  final bool facingRight;
  final Object? hitTrigger;
  final bool ko;
  final Uint8List? photo;

  @override
  State<FighterAvatar> createState() => _FighterAvatarState();
}

class _FighterAvatarState extends State<FighterAvatar> with TickerProviderStateMixin {
  ui.Image? _face;

  @override
  void initState() {
    super.initState();
    _decodePhoto();
  }

  Future<void> _decodePhoto() async {
    final bytes = widget.photo;
    if (bytes == null) {
      if (_face != null) setState(() => _face = null);
      return;
    }
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 256);
      final frame = await codec.getNextFrame();
      if (!mounted || widget.photo != bytes) return;
      setState(() => _face = frame.image);
    } catch (e) {
      debugPrint('photo decode failed: $e');
      if (mounted) setState(() => _face = null);
    }
  }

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
    if (widget.photo != oldWidget.photo) _decodePhoto();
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
            face: _face,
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
    this.face,
  });

  final Color color;
  final bool facingRight;
  final double bob;
  final double hit;
  final bool ko;
  final ui.Image? face;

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
    final face = this.face;
    if (face == null) {
      final headC = Offset(0, -s * 0.3);
      canvas.drawCircle(headC, s * 0.11, body);
      // ハチマキ
      canvas.drawRect(
        Rect.fromCenter(center: headC.translate(0, -s * 0.03), width: s * 0.23, height: s * 0.04),
        Paint()..color = Colors.white,
      );
      // 目（構えの方向）
      canvas.drawCircle(headC.translate(s * 0.05, s * 0.01), s * 0.015, Paint()..color = Colors.black);
    } else {
      _paintFace(canvas, face, Offset(0, -s * 0.33), s * 0.15);
    }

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

  /// 顔写真を中央の正方形で切り抜き、円に収めて描く（大きめの頭＝デフォルメ風）。
  void _paintFace(Canvas canvas, ui.Image img, Offset c, double r) {
    canvas.save();
    // 左向きのときは全体を左右反転しているので、写真だけ元に戻す
    if (!facingRight) {
      canvas.translate(c.dx, 0);
      canvas.scale(-1, 1);
      canvas.translate(-c.dx, 0);
    }
    final dst = Rect.fromCircle(center: c, radius: r);
    final side = img.width < img.height ? img.width : img.height;
    final src = Rect.fromLTWH((img.width - side) / 2, (img.height - side) / 2, side.toDouble(), side.toDouble());
    canvas.save();
    canvas.clipPath(Path()..addOval(dst));
    canvas.drawImageRect(img, src, dst, Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
    // プレイヤーの色のふち
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.12
        ..color = color,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FighterPainter old) =>
      old.bob != bob || old.hit != hit || old.ko != ko || old.color != color || old.face != face;
}
