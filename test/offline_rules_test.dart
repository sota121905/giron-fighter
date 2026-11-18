import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:giron_fighter/logic/offline_rules.dart';
import 'package:giron_fighter/models/judge_result.dart';
import 'package:giron_fighter/models/move_type.dart';
import 'package:giron_fighter/services/judge_service.dart';

void main() {
  final rules = OfflineRules(random: Random(0));

  JudgeRequest req(
    String text, {
    List<HistoryEntry> history = const [],
    List<String> previous = const [],
  }) =>
      JudgeRequest(
        topic: 'ゼミ合宿は必要か',
        speakerName: 'アキ',
        opponentName: 'ハル',
        text: text,
        history: history,
        speakerPreviousTexts: previous,
      );

  MoveType move(String text, {List<HistoryEntry> history = const [], List<String> previous = const []}) =>
      rules.judge(req(text, history: history, previous: previous)).move;

  const someHistory = [HistoryEntry(speakerName: 'ハル', text: '合宿は親睦が深まるから必要です')];

  test('普通の意見は jab', () {
    expect(move('合宿は楽しいので行きたいと思います'), MoveType.jab);
  });

  test('根拠・データは strong_punch', () {
    expect(move('アンケートの調査では参加者の8割が満足していました'), MoveType.strongPunch);
    expect(move('例えば去年の合宿では研究テーマが決まった人が多かったです'), MoveType.strongPunch);
  });

  test('問いかけ・前提への指摘は counter', () {
    expect(move('それって本当に合宿じゃないとできないことですか？'), MoveType.counter);
    expect(move('親睦が深まるという前提がそもそも怪しいと思います'), MoveType.counter);
  });

  test('相手の意見を拾うと combo（履歴があるときだけ）', () {
    expect(move('確かに親睦は大事なので、オンラインでも交流会をやれば良い', history: someHistory), MoveType.combo);
    expect(move('ハルさんの意見に加えて、費用の補助もあると良いと思う', history: someHistory), MoveType.combo);
    // 履歴がない最初の発言では combo にしない
    expect(move('確かに親睦は大事なので、オンラインでも交流会をやれば良い'), MoveType.jab);
  });

  test('悪口は self_damage', () {
    final r = rules.judge(req('そんなこと言うなんてバカじゃないの'));
    expect(r.move, MoveType.selfDamage);
    expect(r.reason, contains('人格攻撃'));
  });

  test('同じ主張の繰り返しは self_damage', () {
    final r = rules.judge(req(
      '合宿は絶対に必要だと思います！',
      previous: ['合宿は絶対に必要だと思います'],
    ));
    expect(r.move, MoveType.selfDamage);
    expect(r.reason, contains('繰り返し'));
  });

  test('短すぎる発言は self_damage', () {
    expect(move('はい'), MoveType.selfDamage);
  });

  test('ダメージは 0〜30、長いほど少し増える', () {
    final short = rules.judge(req('合宿は楽しいと思います')).damage;
    final long = rules.judge(req('合宿は楽しいと思います。みんなで夜遅くまで話し合える時間は普段のゼミではなかなか取れないので、貴重な機会になると考えています')).damage;
    expect(long, greaterThan(short));
    for (final t in ['？？？？？？？？？？' * 20, 'データ' * 50]) {
      final d = rules.judge(req(t)).damage;
      expect(d, inInclusiveRange(0, JudgeResult.maxDamage));
    }
  });

  test('実況には発言者の名前が入り、source は offline', () {
    final r = rules.judge(req('例えば去年は3人が参加できませんでした'));
    expect(r.commentary, contains('アキ'));
    expect(r.source, JudgeSource.offline);
  });
}
