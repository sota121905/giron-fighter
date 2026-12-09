import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:giron_fighter/config/app_config.dart';
import 'package:giron_fighter/logic/damage_table.dart';
import 'package:giron_fighter/models/judge_result.dart';
import 'package:giron_fighter/models/move_type.dart';
import 'package:giron_fighter/services/judge_service.dart';
import 'package:giron_fighter/services/llm_judge_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final config = AppConfig.resolve(providerName: 'gemini', geminiKey: 'g-key');

const request = JudgeRequest(
  topic: 'ゼミ合宿は必要か',
  speakerName: 'アキ',
  opponentName: 'ハル',
  text: 'それって本当に合宿じゃないとできないことですか？',
  history: [HistoryEntry(speakerName: 'ハル', text: '合宿は親睦が深まる', move: MoveType.jab)],
);

http.Response geminiResponse(List<Map<String, Object>> parts, {String finish = 'STOP'}) => http.Response.bytes(
      utf8.encode(jsonEncode({
        'candidates': [
          {
            'content': {'role': 'model', 'parts': parts},
            'finishReason': finish,
          },
        ],
      })),
      200,
      headers: {'content-type': 'application/json'},
    );

void main() {
  group('AppConfig.resolve', () {
    test('auto：Gemini のキーがあれば Gemini、なければ Claude', () {
      final g = AppConfig.resolve(anthropicKey: 'a', geminiKey: 'g');
      expect(g.provider, LlmProvider.gemini);
      expect(g.apiKey, 'g');
      expect(g.model, AppConfig.defaultGeminiModel);

      final c = AppConfig.resolve(anthropicKey: 'a');
      expect(c.provider, LlmProvider.claude);
      expect(c.apiKey, 'a');
      expect(c.model, AppConfig.defaultClaudeModel);
    });

    test('LLM_PROVIDER で明示すればそちら', () {
      expect(AppConfig.resolve(providerName: 'claude', anthropicKey: 'a', geminiKey: 'g').provider, LlmProvider.claude);
      final g = AppConfig.resolve(providerName: ' Gemini ', anthropicKey: 'a');
      expect(g.provider, LlmProvider.gemini);
      expect(g.hasApiKey, isFalse); // Gemini を選んだがキーがない → オフライン
      expect(g.apiKeyName, 'GEMINI_API_KEY');
    });

    test('設定に合わせたサービスを作る', () {
      expect(createLlmJudgeService(config), isA<GeminiJudgeService>());
      expect(createLlmJudgeService(AppConfig.resolve(anthropicKey: 'a')), isA<LlmJudgeService>());
    });
  });

  group('GeminiJudgeService', () {
    test('正しい URL・ヘッダー・本文で送り、結果を読む（考えた過程は除く）', () async {
      late http.Request sent;
      final service = GeminiJudgeService(config, client: MockClient((req) async {
        sent = req;
        return geminiResponse([
          {'text': '考え中…', 'thought': true},
          {'text': '{"move":"counter","quality":4,"commentary":"アキのカウンター！","reason":"前提を突いた"}'},
        ]);
      }));

      final r = await service.judge(request);
      expect(r.move, MoveType.counter);
      expect(r.quality, 4);
      expect(r.damage, DamageTable.damageFor(MoveType.counter, 4));
      expect(r.source, JudgeSource.llm);
      expect(r.commentary, 'アキのカウンター！');

      expect(sent.url.toString(),
          'https://generativelanguage.googleapis.com/v1beta/models/${AppConfig.defaultGeminiModel}:generateContent');
      expect(sent.headers['x-goog-api-key'], 'g-key');
      final body = jsonDecode(sent.body) as Map<String, dynamic>;
      expect(body['systemInstruction']['parts'][0]['text'], contains('議論のうまさ'));
      final userText = body['contents'][0]['parts'][0]['text'] as String;
      expect(userText, contains('ハル: 合宿は親睦が深まる'));
      expect(userText, contains('<utterance>'));
      final gen = body['generationConfig'] as Map<String, dynamic>;
      expect(gen['responseMimeType'], 'application/json');
      expect(gen['responseSchema']['properties']['move']['enum'], contains('strong_punch'));
      expect(gen['thinkingConfig'], {'thinkingLevel': 'minimal'});
    });

    test('400 なら任意項目を外した最小構成で1回だけ送り直す', () async {
      final bodies = <Map<String, dynamic>>[];
      final service = GeminiJudgeService(config, client: MockClient((req) async {
        bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
        if (bodies.length == 1) {
          return http.Response('{"error":{"code":400,"message":"thinking is not supported","status":"INVALID_ARGUMENT"}}', 400);
        }
        return geminiResponse([
          {'text': '```json\n{"move":"jab","quality":2,"commentary":"ok","reason":"r"}\n```'},
        ]);
      }));
      final r = await service.judge(request);
      expect(r.move, MoveType.jab);
      expect(bodies, hasLength(2));
      expect(bodies[1]['generationConfig'].containsKey('responseSchema'), isFalse);
      expect(bodies[1]['generationConfig'].containsKey('thinkingConfig'), isFalse);
    });

    test('503（混雑）は1回だけ送り直す', () async {
      var calls = 0;
      final service = GeminiJudgeService(config, client: MockClient((_) async {
        calls++;
        if (calls == 1) {
          return http.Response('{"error":{"code":503,"message":"high demand","status":"UNAVAILABLE"}}', 503);
        }
        return geminiResponse([
          {'text': '{"move":"strong_punch","quality":3,"commentary":"ok","reason":"r"}'},
        ]);
      }));
      expect((await service.judge(request)).move, MoveType.strongPunch);
      expect(calls, 2);

      var calls2 = 0;
      final busy = GeminiJudgeService(config, client: MockClient((_) async {
        calls2++;
        return http.Response('{"error":{"code":503,"message":"high demand","status":"UNAVAILABLE"}}', 503);
      }));
      await expectLater(
          busy.judge(request), throwsA(isA<JudgeException>().having((e) => e.message, 'message', contains('混雑'))));
      expect(calls2, 2);
    });

    test('429（無料枠の回数制限）は分かる説明で JudgeException', () async {
      final service = GeminiJudgeService(config,
          client: MockClient((_) async => http.Response(
              '{"error":{"code":429,"message":"Quota exceeded","status":"RESOURCE_EXHAUSTED"}}', 429)));
      await expectLater(
        service.judge(request),
        throwsA(isA<JudgeException>()
            .having((e) => e.statusCode, 'status', 429)
            .having((e) => e.message, 'message', contains('無料枠'))),
      );
    });

    test('安全フィルタで止められたら refusal', () async {
      final blocked = GeminiJudgeService(config,
          client: MockClient((_) async => http.Response('{"promptFeedback":{"blockReason":"SAFETY"}}', 200)));
      await expectLater(
          blocked.judge(request), throwsA(isA<JudgeException>().having((e) => e.kind, 'kind', JudgeErrorKind.refusal)));

      final safety = GeminiJudgeService(config, client: MockClient((_) async => geminiResponse([], finish: 'SAFETY')));
      await expectLater(
          safety.judge(request), throwsA(isA<JudgeException>().having((e) => e.kind, 'kind', JudgeErrorKind.refusal)));
    });

    test('move がない応答は JudgeException（オフライン判定に切り替わる）', () async {
      final service = GeminiJudgeService(config, client: MockClient((_) async => geminiResponse([{'text': '判定できません'}])));
      await expectLater(service.judge(request), throwsA(isA<JudgeException>()));
    });

    test('キーがなければ送信しない', () async {
      var called = false;
      final service = GeminiJudgeService(AppConfig.resolve(providerName: 'gemini'), client: MockClient((_) async {
        called = true;
        return http.Response('', 200);
      }));
      await expectLater(service.judge(request), throwsA(isA<JudgeException>()));
      expect(called, isFalse);
    });

    test('接続テストは fallbacks の構成を試さない', () {
      expect(GeminiJudgeService(config).testVariants, isNot(contains(RequestVariant.noFallbacks)));
    });
  });
}
