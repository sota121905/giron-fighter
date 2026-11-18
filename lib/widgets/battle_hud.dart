import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../models/battle_state.dart';
import '../models/side.dart';
import 'hp_bar.dart';

/// 画面上部：顔アイコン・斜めの HP バー・中央のラウンドタイマー・名前・お題。
class BattleHud extends StatelessWidget {
  const BattleHud({super.key, required this.state, this.secondsLeft});

  final BattleState state;

  /// 残り秒数。null ならタイマーなし（∞ 表示）。
  final int? secondsLeft;

  @override
  Widget build(BuildContext context) {
    Widget bar(Side s) {
      final p = state.player(s);
      final isLeft = s == Side.left;
      return Expanded(
        child: Column(
          crossAxisAlignment: isLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            HpBar(ratio: p.hpRatio, color: AppColors.of(s), mirrored: !isLeft, height: 26),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: isLeft ? MainAxisAlignment.start : MainAxisAlignment.end,
              children: [
                if (!isLeft) _ComboChip(count: state.combo[s] ?? 0),
                Flexible(
                  child: Text(
                    p.name,
                    overflow: TextOverflow.ellipsis,
                    style: arcadeText(size: 16, color: Colors.white, outline: 1.5, italic: false),
                  ),
                ),
                if (isLeft) _ComboChip(count: state.combo[s] ?? 0),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xCC000000), Colors.transparent],
        ),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Portrait(side: Side.left, state: state),
              const SizedBox(width: 6),
              bar(Side.left),
              _Timer(secondsLeft: secondsLeft),
              bar(Side.right),
              const SizedBox(width: 6),
              _Portrait(side: Side.right, state: state),
            ],
          ),
          if (state.topic.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '— ${state.topic} —',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: Colors.white, shadows: outlineShadows(width: 1)),
              ),
            ),
        ],
      ),
    );
  }
}

/// 名前の頭文字を大きく描いた顔アイコン。
class _Portrait extends StatelessWidget {
  const _Portrait({required this.side, required this.state});
  final Side side;
  final BattleState state;

  @override
  Widget build(BuildContext context) {
    final p = state.player(side);
    final color = AppColors.of(side);
    final initial = p.name.isEmpty ? '?' : p.name.characters.first.toUpperCase();
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, 0.3)!, Color.lerp(color, Colors.black, 0.4)!],
        ),
        border: Border.all(color: p.isKo ? Colors.white24 : AppColors.gold, width: 3),
        borderRadius: BorderRadius.circular(6),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: arcadeText(size: 26, color: p.isKo ? Colors.white38 : Colors.white, outline: 2, italic: false),
      ),
    );
  }
}

class _Timer extends StatelessWidget {
  const _Timer({required this.secondsLeft});
  final int? secondsLeft;

  @override
  Widget build(BuildContext context) {
    final s = secondsLeft;
    final danger = s != null && s <= 10;
    return Container(
      width: 72,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      padding: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.6),
        border: Border.all(color: AppColors.gold, width: 2),
        borderRadius: BorderRadius.circular(6),
      ),
      alignment: Alignment.center,
      child: Text(
        s == null ? '∞' : '$s',
        style: arcadeText(size: 30, color: danger ? const Color(0xFFFF1744) : AppColors.gold, italic: false),
      ),
    );
  }
}

class _ComboChip extends StatelessWidget {
  const _ComboChip({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count < 2) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: const Color(0xFF00E5FF), borderRadius: BorderRadius.circular(3)),
      child: Text('$count HIT', style: arcadeText(size: 11, color: Colors.black, outline: 0, italic: false)),
    );
  }
}
