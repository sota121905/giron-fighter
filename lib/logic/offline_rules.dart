import 'dart:math' as math;

import '../models/judge_result.dart';
import '../models/move_type.dart';
import '../services/judge_service.dart';

/// LLM を使わない簡易判定。キーワードと発言の長さで技を決める。
///
/// 優先順位: 自滅（悪口 > 繰り返し > 短すぎ）> カウンター > 強パンチ > コンボ > 弱パンチ
class OfflineRules {
  OfflineRules({math.Random? random}) : _random = random ?? math.Random();

  final math.Random _random;

  static const minLength = 5;

  static final insultPattern = RegExp(
    r'(バカ|ばか|馬鹿|アホ|あほ|黙れ|だまれ|うるさい|頭悪|あたまわる|センスない|キモ|きも|ふざけ|ムカつ|お前|おまえ)',
  );

  static final counterPattern = RegExp(
    r'(なぜ|何故|なんで|どうして|本当に|ほんとに|根拠は|ソースは|前提|矛盾|反例|とは限らない|それって|逆に|一方で|しかし|'
    r'では[？?]|ですか[？?]|でしょうか|[？?])',
  );

  static final evidencePattern = RegExp(
    r'(データ|調査|研究|統計|論文|実験|事例|具体的|例えば|たとえば|実際に|実際|ソース|報告|'
    r'[0-9０-９]+\s*(%|％|割|人|倍|年|件|万|億))',
  );

  static final buildPattern = RegExp(
    r'(さっき|先ほど|さきほど|今の|おっしゃ|言う通り|言うとおり|確かに|たしかに|なるほど|に加えて|さらに|'
    r'それを踏まえ|それなら|だとすると|その意見|その点|賛成|同意)',
  );

  JudgeResult judge(JudgeRequest req) {
    final text = req.text.trim();
    final length = text.replaceAll(RegExp(r'\s'), '').length;

    if (insultPattern.hasMatch(text)) {
      return _result(MoveType.selfDamage, 12, req, '人格攻撃・悪口');
    }
    if (_isRepeat(text, req.speakerPreviousTexts)) {
      return _result(MoveType.selfDamage, 8, req, '同じ主張の繰り返し');
    }
    if (length < minLength) {
      return _result(MoveType.selfDamage, 4, req, '中身が短すぎる');
    }

    final lengthBonus = math.min(length ~/ 15, 6);
    final counterHits = counterPattern.allMatches(text).length;
    final evidenceHits = evidencePattern.allMatches(text).length;
    final buildHits =
        buildPattern.allMatches(text).length + (req.opponentName.isNotEmpty && text.contains(req.opponentName) ? 1 : 0);

    if (counterHits > 0) {
      final dmg = 14 + lengthBonus + math.min(counterHits - 1, 3) * 2 + (evidenceHits > 0 ? 3 : 0);
      return _result(MoveType.counter, dmg, req, '相手の前提を突く問いかけ');
    }
    if (evidenceHits > 0) {
      final dmg = 12 + lengthBonus + math.min(evidenceHits - 1, 3) * 2;
      return _result(MoveType.strongPunch, dmg, req, '根拠・具体例あり');
    }
    if (buildHits > 0 && req.history.isNotEmpty) {
      final dmg = 8 + lengthBonus + math.min(buildHits - 1, 2) * 2;
      return _result(MoveType.combo, dmg, req, '前の意見を拾って発展');
    }
    return _result(MoveType.jab, 4 + lengthBonus, req, '普通の意見');
  }

  /// 文字 2-gram の Jaccard 係数で「ほぼ同じ発言」を検出する。
  static bool _isRepeat(String text, List<String> previous) {
    final a = _bigrams(text);
    if (a.length < 4) return false;
    for (final p in previous) {
      final b = _bigrams(p);
      if (b.isEmpty) continue;
      final inter = a.intersection(b).length;
      final union = a.union(b).length;
      if (inter / union >= 0.6) return true;
    }
    return false;
  }

  static Set<String> _bigrams(String s) {
    final t = s.replaceAll(RegExp(r'[\s、。,.！!？?「」]'), '');
    return {for (var i = 0; i + 1 < t.length; i++) t.substring(i, i + 2)};
  }

  JudgeResult _result(MoveType move, int damage, JudgeRequest req, String reason) {
    final lines = _commentary[move]!;
    final line =
        lines[_random.nextInt(lines.length)].replaceAll('{p}', req.speakerName).replaceAll('{o}', req.opponentName);
    return JudgeResult(
      move: move,
      damage: damage.clamp(0, JudgeResult.maxDamage),
      commentary: line,
      reason: reason,
      source: JudgeSource.offline,
    );
  }

  static const _commentary = {
    MoveType.jab: [
      '{p}、まずは軽く牽制のジャブ！',
      '{p}の様子見の一撃！まだまだ序盤だ！',
      '堅実に意見を置いていく{p}！',
    ],
    MoveType.strongPunch: [
      '出たァ！{p}の根拠つき強パンチ！これは重い！',
      'データで殴る！{p}、説得力の右ストレート！',
      '具体例が刺さった！{p}の一撃に{o}、たまらず後退！',
    ],
    MoveType.counter: [
      'カウンター！{p}、{o}の前提を鋭く突いたァ！',
      'その問いは痛い！{p}の切り返しが決まった！',
      '読んでいた！{p}、見事なカウンター！',
    ],
    MoveType.combo: [
      '{p}、相手の意見を拾ってつなげる！コンボだ！',
      '議論が広がる！{p}の連続技！',
      '受けて、返して、さらに重ねる！{p}のコンボ！',
    ],
    MoveType.selfDamage: [
      'おっと{p}、これは自滅！自分にダメージ！',
      '{p}、話が空回り！足がもつれたか！',
      'あーっと！{p}、自ら体勢を崩してしまった！',
    ],
  };
}
