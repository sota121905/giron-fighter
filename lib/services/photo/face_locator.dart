import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../../logic/face_crop.dart';

/// 写真の中の顔の位置を探す。
abstract class FaceLocator {
  /// 顔の枠（画像の縦横を 0〜1 とした Rect）。見つからない・失敗したら null。
  Future<Rect?> locate(Uint8List image);
}

/// Gemini（画像も読める）に顔の位置を聞く。判定と同じキー・モデルを使う。
class GeminiFaceLocator implements FaceLocator {
  GeminiFaceLocator(this.config, {http.Client? client, this.timeout = const Duration(seconds: 10)})
      : _client = client ?? http.Client();

  final AppConfig config;
  final http.Client _client;
  final Duration timeout;

  static const prompt = 'Find the face of the main person in this photo (the largest / most prominent face). '
      'Return box_2d as [ymin, xmin, ymax, xmax] normalized to 0-1000, covering the whole head '
      'from the top of the hair to the chin. If there is no human face, set found to false.';

  static final Map<String, Object> responseSchema = {
    'type': 'OBJECT',
    'properties': {
      'found': {'type': 'BOOLEAN'},
      'box_2d': {
        'type': 'ARRAY',
        'items': {'type': 'INTEGER'},
      },
    },
    'required': ['found'],
  };

  Uri get endpoint {
    final base = config.apiUrl.endsWith('/') ? config.apiUrl.substring(0, config.apiUrl.length - 1) : config.apiUrl;
    return Uri.parse('$base/models/${config.model}:generateContent');
  }

  static String mimeOf(Uint8List b) {
    if (b.length > 4 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'image/png';
    if (b.length > 12 && b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) return 'image/webp';
    return 'image/jpeg';
  }

  Map<String, Object> buildBody(Uint8List image, {bool minimal = false}) => {
        'contents': [
          {
            'role': 'user',
            'parts': [
              {
                'inlineData': {'mimeType': mimeOf(image), 'data': base64Encode(image)},
              },
              {'text': prompt},
            ],
          },
        ],
        'generationConfig': {
          'maxOutputTokens': 300,
          'responseMimeType': 'application/json',
          if (!minimal) 'responseSchema': responseSchema,
          if (!minimal) 'thinkingConfig': {'thinkingLevel': 'minimal'},
        },
      };

  @override
  Future<Rect?> locate(Uint8List image) async {
    if (!config.hasApiKey) return null;
    try {
      return await _locate(image).timeout(timeout);
    } catch (e) {
      debugPrint('face locate failed: $e');
      return null;
    }
  }

  Future<Rect?> _locate(Uint8List image) async {
    Future<http.Response> send({bool minimal = false}) => _client.post(
          endpoint,
          headers: {'content-type': 'application/json', 'x-goog-api-key': config.apiKey},
          body: jsonEncode(buildBody(image, minimal: minimal)),
        );
    var r = await send();
    if (r.statusCode == 503) r = await send();
    if (r.statusCode == 400) r = await send(minimal: true);
    if (r.statusCode != 200) {
      debugPrint('face locate HTTP ${r.statusCode}: ${utf8.decode(r.bodyBytes)}');
      return null;
    }
    return parseResponse(utf8.decode(r.bodyBytes));
  }

  /// generateContent のレスポンスから顔の枠を取り出す。
  static Rect? parseResponse(String body) {
    try {
      final m = jsonDecode(body);
      final parts = m['candidates']?[0]?['content']?['parts'];
      if (parts is! List) return null;
      var text = parts
          .whereType<Map<String, dynamic>>()
          .where((p) => p['thought'] != true)
          .map((p) => p['text']?.toString() ?? '')
          .join()
          .trim();
      // ```json ... ``` で囲まれていても読む
      final start = text.indexOf('{'), end = text.lastIndexOf('}');
      if (start < 0 || end <= start) return null;
      text = text.substring(start, end + 1);
      final j = jsonDecode(text);
      if (j is! Map || j['found'] == false) return null;
      return FaceCrop.fromBox2d(j['box_2d']);
    } catch (_) {
      return null;
    }
  }
}
