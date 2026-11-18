import '../models/move_type.dart';
import '../models/utterance.dart';

/// 結果画面用の集計。
class BattleStats {
  const BattleStats._();

  /// 自滅を除いて、実ダメージが最大の発言。同点なら先に出たもの。
  static Utterance? mvp(List<Utterance> log) => _maxBy(log.where((u) => u.result.move != MoveType.selfDamage));

  /// カウンターのうち、実ダメージが最大の発言。
  static Utterance? bestCounter(List<Utterance> log) => _maxBy(log.where((u) => u.result.move == MoveType.counter));

  static Utterance? _maxBy(Iterable<Utterance> items) {
    Utterance? best;
    for (final u in items) {
      if (best == null || u.appliedDamage > best.appliedDamage) best = u;
    }
    return best;
  }
}
