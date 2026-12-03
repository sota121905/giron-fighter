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
    // デモ向けの超短期決戦：2人合わせて4〜5発言ほどで決着する強さ。
    // 普通の意見（jab / quality 2）でも4発で K.O.、強い技が入れば2発で K.O.。
    // じっくり遊ぶなら全体を 1/4 くらいにする。
    MoveType.jab: [15, 25, 30, 35, 40],
    MoveType.strongPunch: [30, 40, 50, 55, 60],
    MoveType.counter: [35, 45, 55, 65, 70],
    MoveType.combo: [25, 30, 35, 40, 50],
    MoveType.selfDamage: [15, 20, 25, 30, 35],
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
