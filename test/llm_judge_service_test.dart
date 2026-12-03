import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:giron_fighter/config/app_config.dart';
import 'package:giron_fighter/logic/damage_table.dart';
import 'package:giron_fighter/models/judge_result.dart';
import 'package:giron_fighter/models/move_type.dart';
import 'package:giron_fighter/services/fallback_judge_service.dart';
import 'package:giron_fighter/services/judge_service.dart';
import 'package:giron_fighter/services/llm_judge_service.dart';
import 'package:giron_fighter/services/offline_judge_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const config = AppConfig(
  apiKey: 'test-key',
  model: 'claude-opus-5-5',
  apiUrl: 'https://example.test/v1/messages',
  effort: 'low',
  timeout: Duration(seconds: 5),
);

const request = JudgeRequest(
  topic: 'ゼミ合宿は必要か',
  speakerName: 'アキ',
  opponentName: 'ハル',
  text: 'それって本当に合宿じゃないとできないことですか？',
  history: [HistoryEntry(speakerName: 'ハル', text: '合宿は親睦が深まる', move: MoveType.jab)],
);

http.Response apiResponse(String text, {String stopReason = 'end_turn'}) => http.Response.bytes(
      utf8.encode(jsonEncode({
        'type': 'message',
        'role': 'assistant',
        'stop_reason': stopReason,
        'content': [
          {'type': 'thinking', 'thinking': ''},
          {'type': 'text', 'text': text},
        ],
      })),
      200,
      headers: {'content-type': 'application/json'},
    );

void main() {
  group('LlmJudgeService', () {
    test('正しいヘッダーと本文で送り、結果を読む', () async {
      late http.Request sent;
      final service = LlmJudgeService(config, client: MockClient((req) async {
        sent = req;
        return apiResponse('{"move":"counter","quality":4,"commentary":"アキのカウンター！","reason":"前提を突いた"}');
      }));

      final r = await service.judge(request);
      expect(r.move, MoveType.counter);
      expect(r.quality, 4);
      expect(r.damage, DamageTable.damageFor(MoveType.counter, 4));
      expect(r.source, JudgeSource.llm);

      expect(sent.headers['x-api-key'], 'test-key');
      expect(sent.headers['anthropic-version'], LlmJudgeService.apiVersion);
      expect(sent.headers['anthropic-dangerous-direct-browser-access'], 'true');
      final body = jsonDecode(sent.body) as Map<String, dynamic>;
      expect(body['model'], 'claude-opus-5-5');
      expect(body['system'], contains('議論のうまさ'));
      expect(body['output_config']['format']['type'], 'json_schema');
      expect(body['output_config']['effort'], 'low');
      expect(body.containsKey('temperature'), isFalse);
      final userText = body['messages'][0]['content'] as String;
      expect(userText, contains('ゼミ合宿は必要か'));
      expect(userText, contains('ハル: 合宿は親睦が深まる'));
      expect(userText, contains('<utterance>'));
    });

    test('fallbacks はサポートするモデルにだけ付ける', () {
      final opus = LlmJudgeService(config).buildBody(request);
      expect(opus['fallbacks'], 'default');
      const haikuConfig = AppConfig(
        apiKey: 'k',
        model: 'claude-haiku-5-5',
        apiUrl: 'u',
        effort: 'low',
        timeout: Duration(seconds: 1),
      );
      expect(LlmJudgeService(haikuConfig).buildBody(request).containsKey('fallbacks'), isFalse);
    });

    test('HTTP エラーは JudgeException', () async {
      final service = LlmJudgeService(config,
          client: MockClient((_) async => http.Response(
              '{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}', 401)));
      expect(
        () => service.judge(request),
        throwsA(isA<JudgeException>().having((e) => e.message, 'message', contains('invalid x-api-key'))),
      );
    });

    test('400 なら任意項目を外した最小構成で1回だけ送り直す', () async {
      final bodies = <Map<String, dynamic>>[];
      final headers = <Map<String, String>>[];
      final service = LlmJudgeService(config, client: MockClient((req) async {
        bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
        headers.add(req.headers);
        if (bodies.length == 1) {
          return http.Response('{"type":"error","error":{"type":"invalid_request_error","message":"bad field"}}', 400);
        }
        return apiResponse('{"move":"jab","damage":5,"commentary":"ok","reason":"r"}');
      }));
      final r = await service.judge(request);
      expect(r.move, MoveType.jab);
      expect(bodies, hasLength(2));
      expect(bodies[0].containsKey('output_config'), isTrue);
      expect(bodies[1].containsKey('output_config'), isFalse);
      expect(bodies[1].containsKey('fallbacks'), isFalse);
      expect(headers[1].containsKey('anthropic-beta'), isFalse);
    });

    test('最小構成でも 400 なら JudgeException', () async {
      var calls = 0;
      final service = LlmJudgeService(config, client: MockClient((_) async {
        calls++;
        return http.Response('{"error":{"message":"model not found"}}', 400);
      }));
      await expectLater(service.judge(request), throwsA(isA<JudgeException>()));
      expect(calls, 2);
    });

    test('refusal は JudgeException', () async {
      final service = LlmJudgeService(config, client: MockClient((_) async => apiResponse('', stopReason: 'refusal')));
      expect(() => service.judge(request), throwsA(isA<JudgeException>()));
    });

    test('壊れた判定 JSON（move なし）は JudgeException', () async {
      final service = LlmJudgeService(config, client: MockClient((_) async => apiResponse('判定できません')));
      expect(() => service.judge(request), throwsA(isA<JudgeException>()));
    });

    test('接続テスト用の構成ごとに任意項目を外せる', () {
      final s = LlmJudgeService(config);
      Map<String, dynamic> body(RequestVariant v) => s.buildBody(request, variant: v);

      expect(body(RequestVariant.full)['fallbacks'], 'default');
      expect(body(RequestVariant.full)['output_config'], containsPair('format', isNotNull));
      expect(s.buildHeaders()['anthropic-beta'], isNotNull);

      expect(body(RequestVariant.noFallbacks).containsKey('fallbacks'), isFalse);
      expect(body(RequestVariant.noFallbacks)['output_config'], containsPair('format', isNotNull));
      expect(s.buildHeaders(variant: RequestVariant.noFallbacks).containsKey('anthropic-beta'), isFalse);

      expect(body(RequestVariant.noStructured)['fallbacks'], 'default');
      expect((body(RequestVariant.noStructured)['output_config'] as Map).containsKey('format'), isFalse);
      expect(body(RequestVariant.noStructured)['output_config'], containsPair('effort', 'low'));

      expect(body(RequestVariant.minimal).containsKey('output_config'), isFalse);
      expect(body(RequestVariant.minimal).containsKey('fallbacks'), isFalse);
      expect(s.buildHeaders(variant: RequestVariant.minimal).containsKey('anthropic-beta'), isFalse);
    });

    test('retryMinimal: false なら 400 でも送り直さない', () async {
      var calls = 0;
      final service = LlmJudgeService(config, client: MockClient((_) async {
        calls++;
        return http.Response('{"error":{"type":"invalid_request_error","message":"bad"}}', 400);
      }));
      await expectLater(
        service.judgeWith(request, retryMinimal: false),
        throwsA(isA<JudgeException>().having((e) => e.statusCode, 'status', 400)),
      );
      expect(calls, 1);
    });

    test('失敗の種類が分かる（HTTP・ネットワーク・拒否・キーなし）', () async {
      Future<JudgeException> fail(LlmJudgeService s) async {
        try {
          await s.judge(request);
        } on JudgeException catch (e) {
          return e;
        }
        throw StateError('should fail');
      }

      final http401 = await fail(LlmJudgeService(config,
          client: MockClient((_) async => http.Response(
              '{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}', 401))));
      expect(http401.kind, JudgeErrorKind.http);
      expect(http401.statusCode, 401);
      expect(JudgeException.describe(http401), 'HTTP 401: authentication_error: invalid x-api-key');

      final net = await fail(LlmJudgeService(config,
          client: MockClient((_) async => throw http.ClientException('XMLHttpRequest error.'))));
      expect(net.kind, JudgeErrorKind.network);
      expect(JudgeException.describe(net), contains('CORS'));

      final refusal = await fail(LlmJudgeService(config, client: MockClient((_) async => apiResponse('', stopReason: 'refusal'))));
      expect(refusal.kind, JudgeErrorKind.refusal);

      const noKey = AppConfig(apiKey: '', model: 'm', apiUrl: 'u', effort: 'low', timeout: Duration(seconds: 1));
      expect((await fail(LlmJudgeService(noKey))).kind, JudgeErrorKind.noKey);

      expect(JudgeException.describe(TimeoutException('t'), timeout: const Duration(seconds: 12)), contains('12秒'));
    });

    test('API キーがなければ送信しない', () async {
      var called = false;
      const noKey = AppConfig(apiKey: '', model: 'm', apiUrl: 'u', effort: 'low', timeout: Duration(seconds: 1));
      final service = LlmJudgeService(noKey, client: MockClient((_) async {
        called = true;
        return http.Response('', 200);
      }));
      await expectLater(service.judge(request), throwsA(isA<JudgeException>()));
      expect(called, isFalse);
    });
  });

  group('FallbackJudgeService', () {
    test('LLM が成功すればその結果', () async {
      final s = FallbackJudgeService(
        primary: LlmJudgeService(config, client: MockClient((_) async => apiResponse('{"move":"combo","damage":9}'))),
        fallback: OfflineJudgeService(),
        timeout: const Duration(seconds: 1),
      );
      final r = await s.judge(request);
      expect(r.source, JudgeSource.llm);
      expect(r.move, MoveType.combo);
    });

    test('LLM が失敗したらオフライン判定、通知も呼ぶ', () async {
      Object? notified;
      final s = FallbackJudgeService(
        primary: LlmJudgeService(config, client: MockClient((_) async => http.Response('oops', 500))),
        fallback: OfflineJudgeService(),
        timeout: const Duration(seconds: 1),
        onFallback: (e) => notified = e,
      );
      final r = await s.judge(request);
      expect(r.source, JudgeSource.offline);
      expect(r.move, MoveType.counter); // 「本当に〜ですか？」
      expect(notified, isA<JudgeException>());
    });

    test('LLM が遅すぎたらタイムアウトしてオフライン判定', () async {
      final s = FallbackJudgeService(
        primary: LlmJudgeService(config, client: MockClient((_) => Completer<http.Response>().future)),
        fallback: OfflineJudgeService(),
        timeout: const Duration(milliseconds: 50),
      );
      final r = await s.judge(request);
      expect(r.source, JudgeSource.offline);
    });
  });
}
