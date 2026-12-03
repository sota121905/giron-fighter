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
    // デモ向けの短期決戦。デバッグボタン（quality 4）で
    // 弱パンチ 22 → 強パンチ 32 → カウンター 38 と当てると残り HP 8、4発目のコンボ 26 で K.O.。
    // （全部の技を説明し終えたところで決着する）
    MoveType.jab: [8, 13, 17, 22, 26],
    MoveType.strongPunch: [18, 24, 28, 32, 38],
    MoveType.counter: [20, 28, 33, 38, 44],
    MoveType.combo: [14, 18, 22, 26, 32],
    MoveType.selfDamage: [8, 12, 15, 18, 22],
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
