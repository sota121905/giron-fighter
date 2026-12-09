import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../logic/judge_result_parser.dart';
import '../models/judge_result.dart';
import '../models/move_type.dart';
import 'judge_service.dart';
import 'llm_judge_service.dart';

/// Google Gemini API（無料枠あり）で判定する。
///
/// 判定の基準（システムプロンプト）と送る内容は Claude 版と同じものを使う。
/// キーは Google AI Studio（https://aistudio.google.com/apikey）で無料で発行できる。
class GeminiJudgeService implements TestableJudgeService {
  GeminiJudgeService(this.config, {http.Client? client}) : _client = client ?? http.Client();

  final AppConfig config;
  final http.Client _client;

  /// Gemini には fallbacks がないので、その構成は試さない。
  @override
  List<RequestVariant> get testVariants => const [RequestVariant.full, RequestVariant.noStructured, RequestVariant.minimal];

  /// Gemini の構造化出力用スキーマ（OpenAPI 形式のサブセット）。
  static final Map<String, Object> responseSchema = {
    'type': 'OBJECT',
    'properties': {
      'move': {
        'type': 'STRING',
        'enum': [for (final m in MoveType.values) m.wireName],
      },
      'quality': {'type': 'INTEGER'},
      'commentary': {'type': 'STRING'},
      'reason': {'type': 'STRING'},
    },
    'required': ['move', 'quality', 'commentary', 'reason'],
    'propertyOrdering': ['move', 'quality', 'commentary', 'reason'],
  };

  Uri get endpoint {
    final base = config.apiUrl.endsWith('/') ? config.apiUrl.substring(0, config.apiUrl.length - 1) : config.apiUrl;
    return Uri.parse('$base/models/${config.model}:generateContent');
  }

  /// [variant] の useStructured で JSON スキーマを、useEffort で「考える量を最小に」の指定を付ける。
  Map<String, Object> buildBody(JudgeRequest req, {RequestVariant variant = RequestVariant.full}) => {
        'systemInstruction': {
          'parts': [
            {'text': LlmJudgeService.systemPrompt},
          ],
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': LlmJudgeService.buildUserMessage(req)},
            ],
          },
        ],
        'generationConfig': {
          'maxOutputTokens': 2000,
          if (variant.useStructured) ...{
            'responseMimeType': 'application/json',
            'responseSchema': responseSchema,
          },
          // 判定は短いので、考える時間を最小にして速く返させる（Gemini 3 系の書き方）
          if (variant.useEffort) 'thinkingConfig': {'thinkingLevel': 'minimal'},
        },
      };

  Map<String, String> buildHeaders() => {
        'content-type': 'application/json',
        'x-goog-api-key': config.apiKey,
      };

  @override
  Future<JudgeResult> judge(JudgeRequest request) => judgeWith(request);

  @override
  Future<JudgeResult> judgeWith(
    JudgeRequest request, {
    RequestVariant variant = RequestVariant.full,
    bool retryMinimal = true,
  }) async {
    if (!config.hasApiKey) throw JudgeException('APIキーが設定されていません', kind: JudgeErrorKind.noKey);

    Future<http.Response> send(RequestVariant v) async {
      try {
        return await _client.post(endpoint, headers: buildHeaders(), body: jsonEncode(buildBody(request, variant: v)));
      } on http.ClientException catch (e) {
        debugPrint('Gemini network error (${v.name}): ${e.message}');
        throw JudgeException(e.message, kind: JudgeErrorKind.network);
      }
    }

    var response = await send(variant);
    // 503（混雑）は一時的なことが多いので、1回だけすぐ送り直す
    if (response.statusCode == 503) {
      debugPrint('Gemini 503, retrying once: ${errorMessage(response)}');
      response = await send(variant);
    }
    // 400 は「このモデルではこの項目が使えない」系のことが多いので、最小構成で1回だけ送り直す
    if (response.statusCode == 400 && retryMinimal && variant != RequestVariant.minimal) {
      debugPrint('Gemini 400 (${variant.name}), retrying minimal: ${errorMessage(response)}');
      response = await send(RequestVariant.minimal);
    }

    if (response.statusCode != 200) {
      final msg = errorMessage(response);
      debugPrint('Gemini HTTP ${response.statusCode}: $msg');
      throw JudgeException(msg, kind: JudgeErrorKind.http, statusCode: response.statusCode);
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw JudgeException('レスポンスが JSON ではありません');
    }
    if (decoded is! Map<String, dynamic>) throw JudgeException('想定外のレスポンス');

    if (decoded['promptFeedback']?['blockReason'] != null) {
      throw JudgeException('ブロックされました', kind: JudgeErrorKind.refusal);
    }
    final candidates = decoded['candidates'];
    final first = candidates is List && candidates.isNotEmpty ? candidates.first : null;
    if (first is! Map<String, dynamic>) throw JudgeException('候補が返ってきませんでした');
    final finish = first['finishReason'];
    if (finish == 'SAFETY' || finish == 'PROHIBITED_CONTENT' || finish == 'BLOCKLIST' || finish == 'RECITATION') {
      throw JudgeException('モデルが判定を拒否しました（$finish）', kind: JudgeErrorKind.refusal);
    }

    final parts = first['content']?['parts'];
    final text = parts is List
        ? parts
            .whereType<Map<String, dynamic>>()
            .where((p) => p['thought'] != true) // 考えた過程は除く
            .map((p) => p['text']?.toString() ?? '')
            .join()
        : '';

    final result = JudgeResultParser.parse(text, source: JudgeSource.llm);
    if (result == null) throw JudgeException('判定 JSON を読めませんでした: $text');
    return result;
  }

  /// Gemini のエラー `{"error":{"code":429,"message":"...","status":"RESOURCE_EXHAUSTED"}}` を短くする。
  static String errorMessage(http.Response r) {
    String msg;
    try {
      final m = jsonDecode(utf8.decode(r.bodyBytes));
      final status = m['error']?['status'];
      final message = (m['error']?['message'] ?? r.reasonPhrase ?? '').toString();
      msg = status == null ? message : '$status: $message';
    } catch (_) {
      msg = r.reasonPhrase ?? '';
    }
    if (r.statusCode == 429) msg = '無料枠の回数制限（少し待ってから再試行）: $msg';
    if (r.statusCode == 503) msg = 'Gemini が混雑中（GEMINI_MODEL を変えると直ることも）: $msg';
    return msg;
  }
}
