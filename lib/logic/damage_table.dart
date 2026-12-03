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
    // HP 100 に対して、良い発言（quality 4）が5〜8発ほどで K.O. になる強さ。
    MoveType.jab: [3, 5, 7, 9, 12],
    MoveType.strongPunch: [9, 12, 16, 20, 24],
    MoveType.counter: [11, 14, 18, 23, 28],
    MoveType.combo: [7, 9, 12, 15, 18],
    MoveType.selfDamage: [5, 7, 10, 13, 16],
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
