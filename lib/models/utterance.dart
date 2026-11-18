import 'judge_result.dart';
import 'side.dart';

/// 判定とダメージ適用まで済んだ1発言。ログと結果画面に使う。
class Utterance {
  const Utterance({
    required this.id,
    required this.speaker,
    required this.text,
    required this.result,
    required this.target,
    required this.appliedDamage,
    required this.comboCount,
  });

  final int id;
  final Side speaker;
  final String text;
  final JudgeResult result;

  /// ダメージを受けた側（self_damage なら speaker 自身）。
  final Side target;

  /// コンボ倍率を反映した実ダメージ。
  final int appliedDamage;

  /// この発言時点での speaker のコンボ数（combo 以外は 0）。
  final int comboCount;
}
