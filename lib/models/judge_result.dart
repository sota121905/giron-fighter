import '../logic/damage_table.dart';
import 'move_type.dart';

/// 判定がどこから来たか。
enum JudgeSource {
  llm('AI判定'),
  offline('簡易判定'),
  debug('デバッグ');

  const JudgeSource(this.label);
  final String label;
}

/// 1発言に対する判定結果。
class JudgeResult {
  const JudgeResult({
    required this.move,
    required this.damage,
    required this.commentary,
    required this.reason,
    this.source = JudgeSource.offline,
    this.quality,
  });

  /// quality（1〜5）から [DamageTable] でダメージを決める。LLM・オフライン判定はこちらを使う。
  factory JudgeResult.fromQuality({
    required MoveType move,
    required int quality,
    required String commentary,
    required String reason,
    JudgeSource source = JudgeSource.offline,
  }) {
    final q = DamageTable.clampQuality(quality);
    return JudgeResult(
      move: move,
      damage: DamageTable.damageFor(move, q).clamp(0, maxDamage),
      commentary: commentary,
      reason: reason,
      source: source,
      quality: q,
    );
  }

  static const int maxDamage = 100;

  final MoveType move;

  /// 発言の質（1〜5）。デバッグボタンなど、ダメージを直接決めたときは null。
  final int? quality;

  /// 0〜[maxDamage] に収められた素のダメージ（コンボ倍率をかける前）。
  final int damage;
  final String commentary;
  final String reason;
  final JudgeSource source;

  JudgeResult copyWith({String? commentary}) => JudgeResult(
        move: move,
        damage: damage,
        commentary: commentary ?? this.commentary,
        reason: reason,
        source: source,
        quality: quality,
      );
}
