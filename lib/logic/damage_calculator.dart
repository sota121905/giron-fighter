import 'dart:math' as math;

import '../models/battle_state.dart';
import '../models/judge_result.dart';
import '../models/move_type.dart';
import '../models/side.dart';
import '../models/utterance.dart';

/// 判定結果からダメージを計算する純粋なロジック。
///
/// ルール:
/// - 素のダメージは 0〜[JudgeResult.maxDamage] に収める
/// - self_damage は発言者自身が受ける
/// - combo は発言者のコンボ数を +1。倍率は 1 + 0.2×(n−1)、上限 [maxComboMultiplier]
/// - combo 以外の技を出すと、その人のコンボ数は 0 に戻る
///   （相手の発言ではリセットしない。交互に話してもコンボがつながるように）
/// - HP は 0 未満にならない
class DamageCalculator {
  const DamageCalculator._();

  static const double comboStep = 0.2;
  static const double maxComboMultiplier = 2.0;

  static double comboMultiplier(int comboCount) {
    if (comboCount <= 1) return 1.0;
    return math.min(1.0 + comboStep * (comboCount - 1), maxComboMultiplier);
  }

  /// [state] に [speaker] の発言 [text] と判定 [result] を適用した新しい状態を返す。
  static BattleState apply(
    BattleState state, {
    required Side speaker,
    required String text,
    required JudgeResult result,
  }) {
    final base = result.damage.clamp(0, JudgeResult.maxDamage);
    final previousCombo = state.combo[speaker] ?? 0;

    final int newCombo;
    final Side target;
    final int damage;
    switch (result.move) {
      case MoveType.selfDamage:
        newCombo = 0;
        target = speaker;
        damage = base;
      case MoveType.combo:
        newCombo = previousCombo + 1;
        target = speaker.opponent;
        damage = (base * comboMultiplier(newCombo)).round();
      case MoveType.jab:
      case MoveType.strongPunch:
      case MoveType.counter:
        newCombo = 0;
        target = speaker.opponent;
        damage = base;
    }

    final targetPlayer = state.player(target);
    final newHp = math.max(0, targetPlayer.hp - damage);

    final utterance = Utterance(
      id: state.log.length + 1,
      speaker: speaker,
      text: text,
      result: result,
      target: target,
      appliedDamage: damage,
      comboCount: result.move == MoveType.combo ? newCombo : 0,
    );

    final next = state.copyWith(
      players: {...state.players, target: targetPlayer.copyWith(hp: newHp)},
      log: [...state.log, utterance],
      combo: {...state.combo, speaker: newCombo},
    );
    return next.copyWith(
      phase: next.winner != null ? BattlePhase.ko : BattlePhase.idle,
      clearActiveSide: true,
      liveText: '',
    );
  }
}
