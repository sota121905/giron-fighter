import '../models/move_type.dart';

/// 「技 × quality（1〜5）」からダメージを決める表。
///
/// LLM にダメージの数字を直接決めさせると判定がぶれるので、LLM には質だけを答えさせ、
/// 数字はここで決める。オフライン判定も同じ表を使う。
///
/// self_damage の quality は「自滅のひどさ」（大きいほど自分へのダメージが大きい）。
class DamageTable {
  const DamageTable._();

  static const minQuality = 1;
  static const maxQuality = 5;

  /// quality 1〜5 に対応する素のダメージ。
  static const Map<MoveType, List<int>> base = {
    MoveType.jab: [2, 3, 4, 6, 8],
    MoveType.strongPunch: [6, 8, 11, 13, 16],
    MoveType.counter: [7, 9, 12, 15, 18],
    MoveType.combo: [5, 6, 8, 10, 12],
    MoveType.selfDamage: [3, 5, 7, 9, 11],
  };

  static int clampQuality(int q) => q.clamp(minQuality, maxQuality);

  /// 技と quality からダメージ（コンボ倍率をかける前）。
  static int damageFor(MoveType move, int quality) => base[move]![clampQuality(quality) - 1];

  /// 古い形式（damage だけ）で返ってきたときに、いちばん近い quality に読み替える。
  static int qualityFromDamage(MoveType move, num damage) {
    final row = base[move]!;
    var best = 0;
    for (var i = 1; i < row.length; i++) {
      if ((row[i] - damage).abs() < (row[best] - damage).abs()) best = i;
    }
    return best + 1;
  }
}
