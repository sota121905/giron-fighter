import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../models/battle_state.dart';
import '../models/judge_result.dart';
import '../models/side.dart';
import 'fighter_avatar.dart';
import 'hit_spark.dart';

/// 左右それぞれのプレイヤー領域。ファイターと操作部（[controls]）を持つ。
class FighterPanel extends StatelessWidget {
  const FighterPanel({
    super.key,
    required this.side,
    required this.state,
    required this.controls,
    this.photo,
  });

  final Side side;
  final BattleState state;
  final Widget controls;

  /// 顔写真。あればファイターの頭になる。
  final Uint8List? photo;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.of(side);
    final last = state.lastHit;
    // 自分が被弾した発言の id をのけぞりトリガーにする
    final hitTrigger = (last != null && last.target == side) ? last.id : null;
    final isActive = state.activeSide == side;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: side == Side.left ? Alignment.centerLeft : Alignment.centerRight,
          end: side == Side.left ? Alignment.centerRight : Alignment.centerLeft,
          colors: [color.withOpacity(isActive ? 0.35 : 0.15), Colors.transparent],
        ),
      ),
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FighterAvatar(
                    color: color,
                    facingRight: side == Side.left,
                    hitTrigger: hitTrigger,
                    ko: state.player(side).isKo,
                    photo: photo,
                  ),
                  HitSpark(
                    trigger: hitTrigger,
                    color: last?.result.move.color ?? Colors.white,
                    power: ((last?.appliedDamage ?? 0) / JudgeResult.maxDamage).clamp(0.0, 1.0),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: controls,
          ),
        ],
      ),
    );
  }
}
