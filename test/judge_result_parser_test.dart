import 'package:flutter_test/flutter_test.dart';
import 'package:giron_fighter/logic/damage_table.dart';
import 'package:giron_fighter/logic/judge_result_parser.dart';
import 'package:giron_fighter/models/move_type.dart';

void main() {
  int dmg(MoveType m, int q) => DamageTable.damageFor(m, q);

  group('JudgeResultParser 正常系', () {
    test('きれいな JSON', () {
      final r = JudgeResultParser.parse(
        '{"move":"counter","quality":4,"commentary":"鋭い！","reason":"前提を突いた"}',
      )!;
      expect(r.move, MoveType.counter);
      expect(r.quality, 4);
      expect(r.damage, dmg(MoveType.counter, 4));
      expect(r.commentary, '鋭い！');
      expect(r.reason, '前提を突いた');
    });

    test('```json フェンスと前後の文章つき', () {
      final r = JudgeResultParser.parse('''
判定します。
```json
{"move": "strong_punch", "quality": 3, "commentary": "データで殴った！", "reason": "根拠"}
```
以上です。''')!;
      expect(r.move, MoveType.strongPunch);
      expect(r.quality, 3);
      expect(r.damage, dmg(MoveType.strongPunch, 3));
    });
  });

  group('JudgeResultParser 値の補正', () {
    test('quality が範囲外なら 1〜5 に収める', () {
      expect(JudgeResultParser.parse('{"move":"jab","quality":9}')!.quality, 5);
      expect(JudgeResultParser.parse('{"move":"jab","quality":-2}')!.quality, 1);
      expect(JudgeResultParser.parse('{"move":"jab","quality":0}')!.quality, 1);
    });

    test('quality が文字列・小数でも読む', () {
      expect(JudgeResultParser.parse('{"move":"jab","quality":"4"}')!.quality, 4);
      expect(JudgeResultParser.parse('{"move":"jab","quality":"3点"}')!.quality, 3);
      expect(JudgeResultParser.parse('{"move":"jab","quality":2.6}')!.quality, 3);
    });

    test('quality がない・読めないなら既定値（2）', () {
      const q = JudgeResultParser.defaultQuality;
      expect(JudgeResultParser.parse('{"move":"jab"}')!.quality, q);
      expect(JudgeResultParser.parse('{"move":"jab","quality":null}')!.quality, q);
      expect(JudgeResultParser.parse('{"move":"jab","quality":"たくさん"}')!.quality, q);
      expect(JudgeResultParser.parse('{"move":"jab"}')!.damage, dmg(MoveType.jab, q));
    });

    test('古い形式（damage だけ）は近い quality に読み替える', () {
      // counter の表は [20, 26, 32, 40, 48]
      expect(JudgeResultParser.parse('{"move":"counter","damage":50}')!.quality, 5);
      expect(JudgeResultParser.parse('{"move":"counter","damage":31}')!.quality, 3);
      expect(JudgeResultParser.parse('{"move":"counter","damage":"25ダメージ"}')!.quality, 2);
      expect(JudgeResultParser.parse('{"move":"jab","damage":-7}')!.quality, 1);
    });

    test('quality と damage が両方あれば quality を使う', () {
      final r = JudgeResultParser.parse('{"move":"counter","quality":2,"damage":30}')!;
      expect(r.quality, 2);
      expect(r.damage, dmg(MoveType.counter, 2));
    });

    test('未知の move は jab、表記ゆれは吸収', () {
      expect(JudgeResultParser.parse('{"move":"hadouken","quality":3}')!.move, MoveType.jab);
      expect(JudgeResultParser.parse('{"move":"Strong-Punch","quality":3}')!.move, MoveType.strongPunch);
      expect(JudgeResultParser.parse('{"move":" SELF_DAMAGE ","quality":3}')!.move, MoveType.selfDamage);
    });

    test('commentary が空なら定型文', () {
      final r = JudgeResultParser.parse('{"move":"combo","quality":3,"commentary":""}')!;
      expect(r.commentary, isNotEmpty);
      expect(r.reason, '');
    });

    test('数値の commentary も文字列にする', () {
      expect(JudgeResultParser.parse('{"move":"jab","commentary":123}')!.commentary, '123');
    });
  });

  group('JudgeResultParser 壊れた JSON', () {
    test('末尾カンマ（jsonDecode は失敗）→ 正規表現で拾う', () {
      final r = JudgeResultParser.parse(
        '{"move":"counter","quality":4,"commentary":"決まった！","reason":"質問",}',
      )!;
      expect(r.move, MoveType.counter);
      expect(r.quality, 4);
      expect(r.commentary, '決まった！');
    });

    test('途中で切れた JSON でも move があれば拾う', () {
      final r = JudgeResultParser.parse('{"move":"combo","quality":3,"commentary":"つなげ')!;
      expect(r.move, MoveType.combo);
      expect(r.quality, 3);
      expect(r.damage, dmg(MoveType.combo, 3));
    });

    test('壊れた古い形式（damage だけ）も拾う', () {
      final r = JudgeResultParser.parse('{"move":"combo","damage":30,"commentary":"つなげ')!;
      expect(r.move, MoveType.combo);
      expect(r.quality, 5); // combo の表は [12, 16, 20, 25, 30]
    });

    test('エスケープされた引用符を含む', () {
      final r = JudgeResultParser.parse(
        '{"move":"jab","quality":2,"commentary":"\\"なるほど\\"と言った！","reason":"x"',
      )!;
      expect(r.commentary, '"なるほど"と言った！');
    });

    test('move がなければ null', () {
      expect(JudgeResultParser.parse('{"quality":3}'), isNull);
    });

    test('JSON でない文字列・空文字・配列は null', () {
      expect(JudgeResultParser.parse('すみません、判定できません'), isNull);
      expect(JudgeResultParser.parse(''), isNull);
      expect(JudgeResultParser.parse('[1,2,3]'), isNull);
    });
  });
}
