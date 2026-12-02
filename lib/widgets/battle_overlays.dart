import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_theme.dart';

/// バトル開始時の「VS 画面 → ROUND 1 → FIGHT!」。終わったら何も描かない。
class RoundStartOverlay extends StatefulWidget {
  const RoundStartOverlay({
    super.key,
    required this.leftName,
    required this.rightName,
    this.onRound,
    this.onFight,
  });

  final String leftName;
  final String rightName;

  /// 「ROUND 1」が出た瞬間（読み上げ用）。
  final VoidCallback? onRound;

  /// 「FIGHT!」が出た瞬間（効果音・聞き取り開始用）。
  final VoidCallback? onFight;

  @override
  State<RoundStartOverlay> createState() => _RoundStartOverlayState();
}

class _RoundStartOverlayState extends State<RoundStartOverlay> with SingleTickerProviderStateMixin {
  // 全体 2.6 秒：VS 〜1.1 秒、ROUND 1 〜1.6 秒、そこで FIGHT!（すぐ話し始められるよう短め）
  static const _vsEnd = 0.42;
  static const _roundEnd = 0.62;

  late final AnimationController _c;
  bool _roundFired = false;
  bool _fightFired = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
      ..addListener(() {
        if (!_roundFired && _c.value >= _vsEnd) {
          _roundFired = true;
          widget.onRound?.call();
        }
        if (!_fightFired && _c.value >= _roundEnd) {
          _fightFired = true;
          widget.onFight?.call();
        }
      })
      ..forward();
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
        builder: (_, __) {
          if (_c.isCompleted) return const SizedBox.shrink();
          final t = _c.value;
          if (t < _vsEnd) return _vs(t / _vsEnd);
          final isFight = t >= _roundEnd;
          final local = isFight ? (t - _roundEnd) / (1 - _roundEnd) : (t - _vsEnd) / (_roundEnd - _vsEnd);
          final pop = Curves.easeOutBack.transform((local * 3).clamp(0.0, 1.0));
          final opacity = (local > 0.8 ? (1 - local) / 0.2 : 1.0).clamp(0.0, 1.0);
          return Container(
            color: Colors.black.withOpacity(0.35 * opacity),
            alignment: Alignment.center,
            child: Opacity(
              opacity: opacity,
              child: Transform.scale(
                scale: isFight ? 0.4 + 0.6 * pop + (1 - pop) * 2 : 0.6 + 0.4 * pop,
                child: Text(
                  isFight ? 'FIGHT!' : 'ROUND 1',
                  style: arcadeText(
                    size: isFight ? 100 : 64,
                    color: isFight ? const Color(0xFFFF3D00) : Colors.white,
                    outline: 4,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 斜めに割れた左右のパネルに名前、真ん中に VS。
  Widget _vs(double t) {
    final slide = Curves.easeOutCubic.transform((t * 2.5).clamp(0.0, 1.0));
    final vsPop = Curves.elasticOut.transform(((t - 0.3) * 2).clamp(0.0, 1.0));
    final fade = t > 0.85 ? (1 - t) / 0.15 : 1.0;
    return Opacity(
      opacity: fade.clamp(0.0, 1.0),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: Colors.black.withOpacity(0.85)),
            Transform.translate(
              offset: Offset(-w * (1 - slide), 0),
              child: ClipPath(
                clipper: _HalfClipper(left: true),
                child: _namePanel(widget.leftName, AppColors.left, Alignment.centerLeft),
              ),
            ),
            Transform.translate(
              offset: Offset(w * (1 - slide), 0),
              child: ClipPath(
                clipper: _HalfClipper(left: false),
                child: _namePanel(widget.rightName, AppColors.right, Alignment.centerRight),
              ),
            ),
            Center(
              child: Transform.scale(
                scale: vsPop,
                child: Transform.rotate(
                  angle: -0.12,
                  child: Text('VS', style: arcadeText(size: 120, color: AppColors.gold, outline: 5)),
                ),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _namePanel(String name, Color color, Alignment align) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: align == Alignment.centerLeft ? Alignment.centerLeft : Alignment.centerRight,
            end: align == Alignment.centerLeft ? Alignment.centerRight : Alignment.centerLeft,
            colors: [color, Color.lerp(color, Colors.black, 0.7)!],
          ),
        ),
        alignment: align,
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: FractionallySizedBox(
          widthFactor: 0.45,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: align,
            child: Text(name, style: arcadeText(size: 56, outline: 3)),
          ),
        ),
      );
}

/// 画面を斜めに半分に切る。
class _HalfClipper extends CustomClipper<Path> {
  _HalfClipper({required this.left});
  final bool left;

  @override
  Path getClip(Size s) {
    final skew = s.height * 0.18;
    return left
        ? (Path()
          ..moveTo(0, 0)
          ..lineTo(s.width / 2 + skew, 0)
          ..lineTo(s.width / 2 - skew, s.height)
          ..lineTo(0, s.height)
          ..close())
        : (Path()
          ..moveTo(s.width / 2 + skew + 6, 0)
          ..lineTo(s.width, 0)
          ..lineTo(s.width, s.height)
          ..lineTo(s.width / 2 - skew + 6, s.height)
          ..close());
  }

  @override
  bool shouldReclip(_HalfClipper old) => old.left != left;
}

/// 決着時の演出。「K.O.」「TIME UP」、勝者名（引き分けなら DRAW）。
class KoOverlay extends StatelessWidget {
  const KoOverlay({super.key, required this.title, required this.winnerName, required this.winnerColor});

  final String title;

  /// null なら引き分け。
  final String? winnerName;
  final Color winnerColor;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1800),
        builder: (_, t, __) {
          final flash = t < 0.12 ? 1 - t / 0.12 : 0.0;
          final textT = Curves.easeOutBack.transform(((t - 0.05) / 0.35).clamp(0.0, 1.0));
          final winnerT = ((t - 0.55) / 0.3).clamp(0.0, 1.0);
          // 文字を少し震わせる
          final jitter = t < 0.5 ? math.sin(t * 90) * 4 * (0.5 - t) : 0.0;
          return Stack(
            fit: StackFit.expand,
            children: [
              Container(color: Colors.black.withOpacity(0.55 * t)),
              Container(color: Colors.white.withOpacity(flash)),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Transform.translate(
                    offset: Offset(jitter, 0),
                    child: Transform.scale(
                      scale: 0.2 + 0.8 * textT + (1 - textT) * 3,
                      child: Opacity(
                        opacity: textT.clamp(0.0, 1.0),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(title, style: arcadeText(size: 120, color: const Color(0xFFFF1744), outline: 5)),
                        ),
                      ),
                    ),
                  ),
                  Opacity(
                    opacity: winnerT,
                    child: Transform.translate(
                      offset: Offset(0, 30 * (1 - winnerT)),
                      child: Text(
                        winnerName == null ? 'DRAW' : '$winnerName WINS',
                        style: arcadeText(size: 40, color: winnerName == null ? Colors.white : winnerColor, outline: 3),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
