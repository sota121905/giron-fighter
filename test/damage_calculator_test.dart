import 'package:flutter_test/flutter_test.dart';
import 'package:giron_fighter/logic/battle_stats.dart';
import 'package:giron_fighter/logic/damage_calculator.dart';
import 'package:giron_fighter/models/battle_state.dart';
import 'package:giron_fighter/models/judge_result.dart';
import 'package:giron_fighter/models/move_type.dart';
import 'package:giron_fighter/models/side.dart';

JudgeResult r(MoveType move, int damage) => JudgeResult(move: move, damage: damage, commentary: '', reason: '');

BattleState hit(BattleState s, Side speaker, MoveType move, int damage) =>
    DamageCalculator.apply(s, speaker: speaker, text: 't', result: r(move, damage));

void main() {
  late BattleState s0;
  setUp(() => s0 = BattleState.initial(topic: 'お題'));

  test('デモの流れ：デバッグボタン（quality 4）で jab → strong → counter はまだ立っていて、combo で K.O.', () {
    BattleState debugHit(BattleState s, MoveType m) => DamageCalculator.apply(s,
        speaker: Side.left,
        text: 't',
        result: JudgeResult.fromQuality(move: m, quality: 4, commentary: '', reason: ''));
    var s = s0;
    for (final m in [MoveType.jab, MoveType.strongPunch, MoveType.counter]) {
      s = debugHit(s, m);
      expect(s.phase, isNot(BattlePhase.ko), reason: '$m の時点ではまだ K.O. しない');
    }
    expect(s.player(Side.right).hp, greaterThan(0));
    s = debugHit(s, MoveType.combo);
    expect(s.phase, BattlePhase.ko);
  });

  group('DamageCalculator', () {
    test('通常技は相手の HP を減らす', () {
      final s = hit(s0, Side.left, MoveType.strongPunch, 18);
      expect(s.player(Side.right).hp, 82);
      expect(s.player(Side.left).hp, 100);
      expect(s.log.single.target, Side.right);
      expect(s.log.single.appliedDamage, 18);
    });

    test('self_damage は自分の HP を減らす', () {
      final s = hit(s0, Side.right, MoveType.selfDamage, 10);
      expect(s.player(Side.right).hp, 90);
      expect(s.player(Side.left).hp, 100);
      expect(s.log.single.target, Side.right);
    });

    test('ダメージは 0〜maxDamage に収める', () {
      expect(hit(s0, Side.left, MoveType.jab, 999).player(Side.right).hp, 100 - JudgeResult.maxDamage);
      expect(hit(s0, Side.left, MoveType.jab, -5).player(Side.right).hp, 100);
    });

    test('コンボは連続で倍率が上がり、上限は 2 倍', () {
      expect(DamageCalculator.comboMultiplier(1), 1.0);
      expect(DamageCalculator.comboMultiplier(2), closeTo(1.2, 1e-9));
      expect(DamageCalculator.comboMultiplier(6), 2.0);
      expect(DamageCalculator.comboMultiplier(20), 2.0);

      var s = hit(s0, Side.left, MoveType.combo, 10); // 1コンボ: 10
      s = hit(s, Side.left, MoveType.combo, 10); // 2コンボ: 12
      expect(s.combo[Side.left], 2);
      expect(s.log.last.appliedDamage, 12);
      expect(s.log.last.comboCount, 2);
      expect(s.player(Side.right).hp, 100 - 10 - 12);
    });

    test('相手の発言ではコンボが切れず、自分が別の技を出すと切れる', () {
      var s = hit(s0, Side.left, MoveType.combo, 10);
      s = hit(s, Side.right, MoveType.jab, 5);
      s = hit(s, Side.left, MoveType.combo, 10);
      expect(s.combo[Side.left], 2);
      s = hit(s, Side.left, MoveType.jab, 5);
      expect(s.combo[Side.left], 0);
      expect(s.log.last.comboCount, 0);
    });

    test('HP は 0 未満にならず、0 で K.O.', () {
      var s = s0;
      for (var i = 0; i < 5; i++) {
        s = hit(s, Side.left, MoveType.counter, 30);
      }
      expect(s.player(Side.right).hp, 0);
      expect(s.phase, BattlePhase.ko);
      expect(s.winner, Side.left);
    });

    test('自滅で自分が倒れたら相手の勝ち', () {
      var s = s0.copyWith(players: {
        ...s0.players,
        Side.left: s0.player(Side.left).copyWith(hp: 5),
      });
      s = hit(s, Side.left, MoveType.selfDamage, 10);
      expect(s.winner, Side.right);
    });
  });

  group('BattleStats', () {
    test('MVP は自滅を除いた最大ダメージ、ベストカウンターはカウンター内の最大', () {
      var s = hit(s0, Side.left, MoveType.selfDamage, 30);
      s = hit(s, Side.right, MoveType.strongPunch, 20);
      s = hit(s, Side.left, MoveType.counter, 15);
      s = hit(s, Side.right, MoveType.counter, 25);
      expect(BattleStats.mvp(s.log)!.id, 4);
      expect(BattleStats.bestCounter(s.log)!.appliedDamage, 25);
    });

    test('該当なしは null', () {
      expect(BattleStats.mvp(const []), isNull);
      expect(BattleStats.bestCounter(hit(s0, Side.left, MoveType.jab, 5).log), isNull);
    });
  });
}
