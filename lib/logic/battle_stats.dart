import '../models/move_type.dart';
import '../models/side.dart';
import '../models/utterance.dart';

class PlayerSummary {
  const PlayerSummary({
    required this.utterances,
    required this.damageDealt,
    required this.selfDamage,
    required this.maxCombo,
    required this.moveCounts,
  });

  final int utterances;
  final int damageDealt;
  final int selfDamage;
  final int maxCombo;
  final Map<MoveType, int> moveCounts;
}

/// 結果画面用の集計。
class BattleStats {
  const BattleStats._();

  /// 自滅を除いて、実ダメージが最大の発言。同点なら先に出たもの。
  static Utterance? mvp(List<Utterance> log) => _maxBy(log.where((u) => u.result.move != MoveType.selfDamage));

  /// カウンターのうち、実ダメージが最大の発言。
  static Utterance? bestCounter(List<Utterance> log) => _maxBy(log.where((u) => u.result.move == MoveType.counter));

  /// [side] のプレイヤーの成績。
  static PlayerSummary summary(List<Utterance> log, Side side) {
    final mine = log.where((u) => u.speaker == side).toList();
    return PlayerSummary(
      utterances: mine.length,
      damageDealt: mine.where((u) => u.target != side).fold(0, (s, u) => s + u.appliedDamage),
      selfDamage: mine.where((u) => u.target == side).fold(0, (s, u) => s + u.appliedDamage),
      maxCombo: mine.fold(0, (m, u) => u.comboCount > m ? u.comboCount : m),
      moveCounts: {
        for (final m in MoveType.values) m: mine.where((u) => u.result.move == m).length,
      },
    );
  }

  static Utterance? _maxBy(Iterable<Utterance> items) {
    Utterance? best;
    for (final u in items) {
      if (best == null || u.appliedDamage > best.appliedDamage) best = u;
    }
    return best;
  }
}
