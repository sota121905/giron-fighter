import 'dart:convert';

import '../models/judge_result.dart';
import 'damage_table.dart';
import '../models/move_type.dart';

/// LLM の出力を [JudgeResult] にする。壊れた JSON にも寛容に対応する。
///
/// 1. ```json フェンスや前後の文章を取り除き、最初の `{` から最後の `}` を取り出す
/// 2. jsonDecode を試す
/// 3. 失敗したら正規表現で各フィールドを拾う
/// 4. move が取れなければ null（呼び出し側でオフライン判定に切り替える）
///
/// 値の補正: 未知の move → jab、quality は 1〜5 に収める（文字列や小数も可）、
/// commentary が空なら定型文。ダメージは [DamageTable] で quality から決める。
class JudgeResultParser {
  const JudgeResultParser._();

  static JudgeResult? parse(String raw, {JudgeSource source = JudgeSource.llm}) {
    final map = _decode(raw) ?? _scrape(raw);
    if (map == null) return null;

    final moveRaw = map['move'];
    if (moveRaw == null) return null;
    final move = MoveType.fromWire(moveRaw.toString()) ?? MoveType.jab;

    final commentary = _string(map['commentary']);
    // quality があればそれを使う。古い形式（damage だけ）なら近い quality に読み替える。どちらもなければ 2。
    final q = _number(map['quality']);
    final d = _number(map['damage']);
    final quality = q != null
        ? q.round()
        : d != null
            ? DamageTable.qualityFromDamage(move, d)
            : defaultQuality;
    return JudgeResult.fromQuality(
      move: move,
      quality: quality,
      commentary: commentary.isEmpty ? '${move.label}が入ったァ！' : commentary,
      reason: _string(map['reason']),
      source: source,
    );
  }

  /// quality が読めなかったときの値（「低めが基本」に合わせて 2）。
  static const defaultQuality = 2;

  static Map<String, dynamic>? _decode(String raw) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    try {
      final decoded = jsonDecode(raw.substring(start, end + 1));
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // 下の _scrape に任せる
    }
    return null;
  }

  static Map<String, dynamic>? _scrape(String raw) {
    String? field(String name) {
      final m = RegExp('"$name"\\s*:\\s*"((?:[^"\\\\]|\\\\.)*)"').firstMatch(raw);
      return m?.group(1);
    }

    String? number(String name) => RegExp('"$name"\\s*:\\s*"?(-?[0-9]+(?:\\.[0-9]+)?)').firstMatch(raw)?.group(1);

    final move = field('move');
    if (move == null) return null;
    return {
      'move': move,
      'quality': number('quality'),
      'damage': number('damage'),
      'commentary': field('commentary')?.replaceAll(r'\"', '"').replaceAll(r'\n', ' '),
      'reason': field('reason')?.replaceAll(r'\"', '"').replaceAll(r'\n', ' '),
    };
  }

  /// 数値・数字を含む文字列を読む。読めなければ null。
  static num? _number(Object? v) {
    num? n;
    if (v is num) {
      n = v;
    } else if (v is String) {
      n = num.tryParse(RegExp(r'-?[0-9]+(\.[0-9]+)?').firstMatch(v)?.group(0) ?? '');
    }
    if (n == null || n.isNaN || n.isInfinite) return null;
    return n;
  }

  static String _string(Object? v) => v == null ? '' : v.toString().trim();
}
