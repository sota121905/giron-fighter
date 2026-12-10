import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../models/move_type.dart';
import '../models/utterance.dart';
import 'source_badge.dart';

/// 技が決まったときに中央にドンと出るテロップ。
class MoveTelop extends StatefulWidget {
  const MoveTelop({super.key, required this.hit});

  final Utterance? hit;

  @override
  State<MoveTelop> createState() => _MoveTelopState();
}

class _MoveTelopState extends State<MoveTelop> with SingleTickerProviderStateMixin {
  // initState で必ず作る。遅延初期化だと、一度も技が出ないまま閉じたとき dispose の中で初めて作られて
  // 例外になり、画面の破棄が途中で止まる（古い画面が残ってタイマーなどが動き続ける）
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  }

  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 2.6, end: 1.0).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 12,
    ),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 88),
  ]).animate(_c);

  late final Animation<double> _opacity = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 6),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 74),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 20),
  ]).animate(_c);

  @override
  void didUpdateWidget(MoveTelop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hit != null && widget.hit?.id != oldWidget.hit?.id) {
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
    final hit = widget.hit;
    if (hit == null) return const SizedBox.shrink();
    final move = hit.result.move;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          if (_c.isDismissed) return const SizedBox.shrink();
          return Opacity(
            opacity: _opacity.value,
            child: Transform.scale(
              scale: _scale.value,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    move.englishLabel,
                    style: arcadeText(size: 48, color: move.color, outline: 3, letterSpacing: 2),
                  ),
                  Text(
                    move.label,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      shadows: outlineShadows(),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    move == MoveType.selfDamage ? '自分に -${hit.appliedDamage}' : '-${hit.appliedDamage}',
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      color: AppColors.gold,
                      shadows: outlineShadows(width: 3),
                    ),
                  ),
                  const SizedBox(height: 2),
                  SourceBadge(source: hit.result.source, fontSize: 12),
                  if (hit.comboCount >= 2)
                    Text(
                      '${hit.comboCount} HIT COMBO!',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                        color: MoveType.combo.color,
                        shadows: outlineShadows(),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
