import 'package:flutter_test/flutter_test.dart';
import 'package:giron_fighter/logic/judge_result_parser.dart';
import 'package:giron_fighter/models/move_type.dart';

void main() {
  group('JudgeResultParser 正常系', () {
    test('きれいな JSON', () {
      final r = JudgeResultParser.parse(
        '{"move":"counter","damage":22,"commentary":"鋭い！","reason":"前提を突いた"}',
      )!;
      expect(r.move, MoveType.counter);
      expect(r.damage, 22);
      expect(r.commentary, '鋭い！');
      expect(r.reason, '前提を突いた');
    });

    test('```json フェンスと前後の文章つき', () {
      final r = JudgeResultParser.parse('''
判定します。
```json
{"move": "strong_punch", "damage": 18, "commentary": "データで殴った！", "reason": "根拠"}
```
以上です。''')!;
      expect(r.move, MoveType.strongPunch);
      expect(r.damage, 18);
    });
  });

  group('JudgeResultParser 値の補正', () {
    test('damage が範囲外なら 0〜30 に収める', () {
      expect(JudgeResultParser.parse('{"move":"jab","damage":99}')!.damage, 30);
      expect(JudgeResultParser.parse('{"move":"jab","damage":-7}')!.damage, 0);
    });

    test('damage が文字列・小数でも読む', () {
      expect(JudgeResultParser.parse('{"move":"jab","damage":"12"}')!.damage, 12);
      expect(JudgeResultParser.parse('{"move":"jab","damage":"15ダメージ"}')!.damage, 15);
      expect(JudgeResultParser.parse('{"move":"jab","damage":7.6}')!.damage, 8);
    });

    test('damage がない・読めないなら 0', () {
      expect(JudgeResultParser.parse('{"move":"jab"}')!.damage, 0);
      expect(JudgeResultParser.parse('{"move":"jab","damage":null}')!.damage, 0);
      expect(JudgeResultParser.parse('{"move":"jab","damage":"たくさん"}')!.damage, 0);
    });

    test('未知の move は jab、表記ゆれは吸収', () {
      expect(JudgeResultParser.parse('{"move":"hadouken","damage":5}')!.move, MoveType.jab);
      expect(JudgeResultParser.parse('{"move":"Strong-Punch","damage":5}')!.move, MoveType.strongPunch);
      expect(JudgeResultParser.parse('{"move":" SELF_DAMAGE ","damage":5}')!.move, MoveType.selfDamage);
    });

    test('commentary が空なら定型文', () {
      final r = JudgeResultParser.parse('{"move":"combo","damage":10,"commentary":""}')!;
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
        '{"move":"counter","damage":20,"commentary":"決まった！","reason":"質問",}',
      )!;
      expect(r.move, MoveType.counter);
      expect(r.damage, 20);
      expect(r.commentary, '決まった！');
    });

    test('途中で切れた JSON でも move があれば拾う', () {
      final r = JudgeResultParser.parse('{"move":"combo","damage":14,"commentary":"つなげ')!;
      expect(r.move, MoveType.combo);
      expect(r.damage, 14);
    });

    test('エスケープされた引用符を含む', () {
      final r = JudgeResultParser.parse(
        '{"move":"jab","damage":5,"commentary":"\\"なるほど\\"と言った！","reason":"x"',
      )!;
      expect(r.commentary, '"なるほど"と言った！');
    });

    test('move がなければ null', () {
      expect(JudgeResultParser.parse('{"damage":10}'), isNull);
    });

    test('JSON でない文字列・空文字・配列は null', () {
      expect(JudgeResultParser.parse('すみません、判定できません'), isNull);
      expect(JudgeResultParser.parse(''), isNull);
      expect(JudgeResultParser.parse('[1,2,3]'), isNull);
    });
  });
}
