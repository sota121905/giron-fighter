import 'dart:math' as math;

import '../models/judge_result.dart';
import '../models/move_type.dart';
import '../services/judge_service.dart';

/// LLM を使わない簡易判定。キーワードと「お題・直前の発言との関連」で技と quality を決める。
/// ダメージは [JudgeResult.fromQuality]（技 × quality の表）で決まる。
///
/// 優先順位:
/// 1. 自滅：悪口 > でたらめ > 繰り返し > 短すぎ
/// 2. お題・直前の発言と関係が薄く、キーワードもない：長文なら自滅、それ以外は jab の最低
///    （関係が薄くてもキーワードがあれば技は認め、quality を1下げる）
/// 3. カウンター（問いかけ・指摘の言葉）> 強パンチ（根拠）> コンボ（拾って発展）> 弱パンチ
///
/// 長さだけでは評価しない。長さのおまけ（quality +1）は、キーワードに当たった発言だけにつける。
class OfflineRules {
  OfflineRules({math.Random? random}) : _random = random ?? math.Random();

  final math.Random _random;

  static const minLength = 5;

  /// これ以上の長さで関係が薄いと「脱線」として自滅にする。
  static const offTopicLength = 30;

  /// キーワードに当たった発言で、これ以上の長さなら quality +1。
  static const detailLength = 40;

  static final insultPattern = RegExp(
    r'(バカ|ばか|馬鹿|アホ|あほ|黙れ|だまれ|うるさい|頭悪|あたまわる|センスない|キモ|きも|ふざけ|ムカつ|お前|おまえ)',
  );

  /// 問いかけ・指摘の言葉。「？」だけでは当たらない。
  static final counterPattern = RegExp(
    r'(なぜ|何故|なんで|どうして|本当に|ほんとに|根拠は|ソースは|前提|矛盾|反例|とは限らない|それって|逆に|'
    r'理由は|理由あ|証拠|言い切れ|じゃないですか|ではないですか|ですか[？?]|ますか[？?]|でしょうか|のでは[？?]|'
    r'だめな|ダメな|どう説明)',
  );

  static final evidencePattern = RegExp(
    r'(データ|調査|研究|統計|論文|実験|事例|具体的|例えば|たとえば|実際に|実際|ソース|報告|アンケート|経験|'
    r'[0-9０-９]+\s*(%|％|割|人|倍|年|件|万|億|円|回|時間))',
  );

  static final numberPattern = RegExp(r'[0-9０-９]');

  static final buildPattern = RegExp(
    r'(さっき|先ほど|さきほど|今の|おっしゃ|言う通り|言うとおり|確かに|たしかに|なるほど|に加えて|さらに|'
    r'それを踏まえ|それなら|だとすると|だったら|その意見|その点|賛成|同意)',
  );

  /// 内容語（漢字・カタカナ・英数字の連なり）。ひらがなは助詞や語尾が多いので関連の判定に使わない。
  static final _contentRun = RegExp(r'[一-龯々〆ヵヶァ-ヴーA-Za-zＡ-Ｚａ-ｚ0-9０-９]{2,}');

  JudgeResult judge(JudgeRequest req) {
    final text = req.text.trim();
    final length = text.replaceAll(RegExp(r'\s'), '').length;

    if (insultPattern.hasMatch(text)) {
      return _result(MoveType.selfDamage, 4, req, '人格攻撃・悪口');
    }
    if (isGibberish(text)) {
      return _result(MoveType.selfDamage, 3, req, '意味の通らない発言');
    }
    if (_isRepeat(text, req.speakerPreviousTexts)) {
      return _result(MoveType.selfDamage, 3, req, '同じ主張の繰り返し');
    }
    if (length < minLength) {
      return _result(MoveType.selfDamage, 1, req, '中身が短すぎる');
    }

    final counterHits = counterPattern.allMatches(text).length;
    final evidenceHits = evidencePattern.allMatches(text).length;
    final buildHits = buildPattern.allMatches(text).length;
    final hasKeyword = counterHits + evidenceHits + buildHits > 0;

    final opponentText = _lastOpponentText(req);
    final mentionsOpponent = req.opponentName.isNotEmpty && text.contains(req.opponentName);
    final opponentOverlap = opponentText == null ? 0 : sharedContent(text, opponentText);
    final related = isRelated(req) || mentionsOpponent;

    if (!related && !hasKeyword) {
      if (length >= offTopicLength) {
        return _result(MoveType.selfDamage, 2, req, 'お題と関係が薄い');
      }
      return _result(MoveType.jab, 1, req, 'お題との関係が薄い');
    }

    // 関係が薄くても、問いかけや根拠のキーワードがあれば技は認めて quality を1下げる。
    // （お題の言葉を言い換えただけの発言や、音声認識の聞き間違いで厳しくなりすぎないように）
    final offTopicPenalty = related ? 0 : 1;
    final note = related ? '' : '（お題との関係は薄め）';
    final detail = length >= detailLength ? 1 : 0;
    final picksUpOpponent = opponentOverlap >= 2 || mentionsOpponent;

    if (counterHits > 0) {
      final q = 2 + (evidenceHits > 0 ? 1 : 0) + (picksUpOpponent ? 1 : 0) + detail - offTopicPenalty;
      return _result(MoveType.counter, q, req, '相手の前提を突く問いかけ$note');
    }
    if (evidenceHits > 0) {
      final q =
          2 + (numberPattern.hasMatch(text) ? 1 : 0) + (evidenceHits >= 2 ? 1 : 0) + detail - offTopicPenalty;
      return _result(MoveType.strongPunch, q, req, '根拠・具体例あり$note');
    }
    if ((buildHits > 0 || mentionsOpponent) && req.history.isNotEmpty) {
      final q = 2 + (picksUpOpponent ? 1 : 0) + detail - offTopicPenalty;
      return _result(MoveType.combo, q, req, '前の意見を拾って発展$note');
    }
    if (!related) {
      return _result(MoveType.jab, 1, req, 'お題との関係が薄い');
    }
    // キーワードなし：長さのおまけはつけない
    return _result(MoveType.jab, 2, req, '普通の意見');
  }

  // ---------------------------------------------------------------- 関連

  /// お題・直前の発言（最大2件）と内容語を共有しているか。比べる相手がなければ true。
  static bool isRelated(JudgeRequest req) {
    final context = [req.topic, ...req.history.reversed.take(2).map((h) => h.text)].join(' ');
    final contextGrams = _contentBigrams(context);
    if (contextGrams.isEmpty) return true;
    return _contentBigrams(req.text).intersection(contextGrams).isNotEmpty;
  }

  /// 2つの文で共有している内容語の 2-gram の数。
  static int sharedContent(String a, String b) => _contentBigrams(a).intersection(_contentBigrams(b)).length;

  static Set<String> _contentBigrams(String s) {
    final out = <String>{};
    for (final m in _contentRun.allMatches(s)) {
      final run = m.group(0)!;
      for (var i = 0; i + 1 < run.length; i++) {
        out.add(run.substring(i, i + 2));
      }
    }
    return out;
  }

  static String? _lastOpponentText(JudgeRequest req) {
    for (final h in req.history.reversed) {
      if (h.speakerName == req.opponentName) return h.text;
    }
    return null;
  }

  // ---------------------------------------------------------------- でたらめ

  /// 同じ文字の連続、文字の種類が少なすぎる、同じ2文字の繰り返しが大半、などを「でたらめ」とみなす。
  static bool isGibberish(String text) {
    final t = text.replaceAll(RegExp(r'[\s、。,.！!？?「」ー〜~…・]'), '');
    if (t.isEmpty) return false;
    // 同じ文字が4つ以上続く（「あああああ」「wwww」）
    if (RegExp(r'(.)\1{3,}').hasMatch(t)) return true;
    if (t.length >= 10) {
      // 使っている文字の種類が少なすぎる（「あいあいあいあいあい」）
      if (t.runes.toSet().length / t.runes.length < 0.25) return true;
      // 同じ2文字（3文字）が繰り返されて全体の大半を占める（「合宿合宿合宿合宿」）
      for (final n in [2, 3]) {
        final counts = <String, int>{};
        for (var i = 0; i + n <= t.length; i++) {
          final g = t.substring(i, i + n);
          counts[g] = (counts[g] ?? 0) + 1;
        }
        final top = counts.values.fold(0, math.max);
        if (top >= 4 && top * n >= t.length * 0.5) return true;
      }
    }
    return false;
  }

  // ---------------------------------------------------------------- 繰り返し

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

  JudgeResult _result(MoveType move, int quality, JudgeRequest req, String reason) {
    final lines = _commentary[move]!;
    final line =
        lines[_random.nextInt(lines.length)].replaceAll('{p}', req.speakerName).replaceAll('{o}', req.opponentName);
    return JudgeResult.fromQuality(
      move: move,
      quality: quality,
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
