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
  });

  static const int maxDamage = 30;

  final MoveType move;

  /// 0〜[maxDamage] に収められた素のダメージ（コンボ倍率をかける前）。
  final int damage;
  final String commentary;
  final String reason;
  final JudgeSource source;
}
