import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:giron_fighter/models/battle_state.dart';
import 'package:giron_fighter/models/judge_result.dart';
import 'package:giron_fighter/models/move_type.dart';
import 'package:giron_fighter/models/side.dart';
import 'package:giron_fighter/providers/battle_controller.dart';
import 'package:giron_fighter/providers/service_providers.dart';
import 'package:giron_fighter/services/judge_service.dart';

class ScriptedJudge implements JudgeService {
  ScriptedJudge(this.onJudge);
  final JudgeResult Function(JudgeRequest) onJudge;
  final requests = <JudgeRequest>[];

  @override
  Future<JudgeResult> judge(JudgeRequest request) async {
    requests.add(request);
    return onJudge(request);
  }
}

void main() {
  ProviderContainer makeContainer(JudgeService judge) {
    final c = ProviderContainer(overrides: [judgeServiceProvider.overrideWithValue(judge)]);
    addTearDown(c.dispose);
    c.read(battleControllerProvider.notifier).start(topic: 'お題', leftName: 'アキ', rightName: 'ハル');
    return c;
  }

  test('発言 → 判定 → ダメージ。履歴とお題が判定に渡る', () async {
    final judge = ScriptedJudge(
      (_) => const JudgeResult(move: MoveType.counter, damage: 20, commentary: 'c', reason: 'r'),
    );
    final c = makeContainer(judge);
    final ctrl = c.read(battleControllerProvider.notifier);

    await ctrl.submit(Side.left, '最初の意見です');
    await ctrl.submit(Side.right, 'それって本当ですか？');

    final s = c.read(battleControllerProvider);
    expect(s.player(Side.right).hp, 80);
    expect(s.player(Side.left).hp, 80);
    expect(s.phase, BattlePhase.idle);

    final second = judge.requests[1];
    expect(second.topic, 'お題');
    expect(second.speakerName, 'ハル');
    expect(second.history.single.speakerName, 'アキ');
    expect(second.history.single.text, '最初の意見です');
    expect(second.lastWasOpponent, isTrue);
  });

  test('判定サービスが例外を投げてもオフライン判定で続行する', () async {
    final c = makeContainer(ScriptedJudge((_) => throw StateError('boom')));
    await c.read(battleControllerProvider.notifier).submit(Side.left, '例えば調査では8割が賛成でした');
    final s = c.read(battleControllerProvider);
    expect(s.log.single.result.source, JudgeSource.offline);
    expect(s.player(Side.right).hp, lessThan(100));
  });

  test('空の発言は無視、K.O. 後の発言も無視', () async {
    final c = makeContainer(ScriptedJudge(
      (_) => const JudgeResult(move: MoveType.counter, damage: 30, commentary: 'c', reason: 'r'),
    ));
    final ctrl = c.read(battleControllerProvider.notifier);
    await ctrl.submit(Side.left, '   ');
    expect(c.read(battleControllerProvider).log, isEmpty);

    for (var i = 0; i < 4; i++) {
      await ctrl.submit(Side.left, '発言$i です');
    }
    expect(c.read(battleControllerProvider).phase, BattlePhase.ko);
    await ctrl.submit(Side.right, '反撃します');
    expect(c.read(battleControllerProvider).log.length, 4);
  });
}
