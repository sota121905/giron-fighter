import 'package:flutter/material.dart';

import '../app_theme.dart';

/// アーケード格ゲー風の HP バー。斜めの枠で、減った分が赤く残ってから遅れて縮む。
/// [mirrored] が true のとき右から左へ減る（右側プレイヤー用）。
class HpBar extends StatelessWidget {
  const HpBar({
    super.key,
    required this.ratio,
    required this.color,
    this.mirrored = false,
    this.height = 22,
  });

  final double ratio;
  final Color color;
  final bool mirrored;
  final double height;

  static const _full = Color(0xFFFFE14D);
  static const _low = Color(0xFFFF1744);

  Color _barColor(double r) => r <= 0.25 ? _low : Color.lerp(_full, color, 0.15)!;

  @override
  Widget build(BuildContext context) {
    // 外側（顔アイコン側）が残り、内側（タイマー側）から減っていく
    final align = mirrored ? Alignment.centerRight : Alignment.centerLeft;
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.skewX(mirrored ? 0.35 : -0.35),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFF2B0000),
          border: Border.all(color: AppColors.gold, width: 2.5),
          boxShadow: const [BoxShadow(color: Colors.black54, offset: Offset(0, 3), blurRadius: 4)],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 遅れて追いかける「ダメージの残像」
            TweenAnimationBuilder<double>(
              tween: Tween(end: ratio),
              duration: const Duration(milliseconds: 1000),
              curve: const Interval(0.45, 1, curve: Curves.easeOut),
              builder: (_, v, __) => FractionallySizedBox(
                alignment: align,
                widthFactor: v.clamp(0, 1),
                child: Container(color: const Color(0xFFD50000)),
              ),
            ),
            TweenAnimationBuilder<double>(
              tween: Tween(end: ratio),
              duration: const Duration(milliseconds: 160),
              builder: (_, v, __) => FractionallySizedBox(
                alignment: align,
                widthFactor: v.clamp(0, 1),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.lerp(_barColor(v), Colors.white, 0.55)!,
                        _barColor(v),
                        Color.lerp(_barColor(v), Colors.black, 0.25)!,
                      ],
                      stops: const [0, 0.45, 1],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
