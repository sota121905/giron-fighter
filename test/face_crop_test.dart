import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:giron_fighter/config/app_config.dart';
import 'package:giron_fighter/logic/face_crop.dart';
import 'package:giron_fighter/services/photo/face_locator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String geminiText(String text) => jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': text},
            ],
          },
        },
      ],
    });

void main() {
  group('FaceCrop', () {
    test('box_2d（y,x 順、0〜1000）を 0〜1 の Rect にする', () {
      final r = FaceCrop.fromBox2d([100, 200, 500, 600])!;
      expect(r.left, closeTo(0.2, 1e-9));
      expect(r.top, closeTo(0.1, 1e-9));
      expect(r.right, closeTo(0.6, 1e-9));
      expect(r.bottom, closeTo(0.5, 1e-9));
    });

    test('おかしな枠は null', () {
      expect(FaceCrop.fromBox2d(null), isNull);
      expect(FaceCrop.fromBox2d([1, 2, 3]), isNull);
      expect(FaceCrop.fromBox2d(['a', 2, 3, 4]), isNull);
      expect(FaceCrop.fromBox2d([500, 500, 505, 505]), isNull); // 小さすぎる
      expect(FaceCrop.fromBox2d([600, 600, 100, 100]), isNull); // 逆向き
    });

    test('顔を中心に、少し上寄りの正方形で切り抜く', () {
      const image = Size(1000, 800);
      final face = FaceCrop.fromBox2d([250, 600, 500, 800])!; // 右寄りの顔（200x200px）
      final r = FaceCrop.squareAround(face, image);
      expect(r.width, closeTo(r.height, 1e-9));
      expect(r.width, closeTo(200 * FaceCrop.zoom, 1e-6));
      expect(r.center.dx, closeTo(700, 1e-6));
      expect(r.center.dy, lessThan(300)); // 顔の中心 300 より上
    });

    test('端の顔でも画像からはみ出さない', () {
      const image = Size(600, 900);
      final r = FaceCrop.squareAround(FaceCrop.fromBox2d([0, 0, 400, 500])!, image);
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.top, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(600 + 1e-9));
      expect(r.bottom, lessThanOrEqualTo(900 + 1e-9));
    });

    test('AI なしは中央の正方形（縦長は上寄り）', () {
      final r = FaceCrop.centerSquare(const Size(600, 1000));
      expect(r.width, 600);
      expect(r.top, closeTo(120, 1e-9));
    });
  });

  group('GeminiFaceLocator', () {
    final config = AppConfig.resolve(providerName: 'gemini', geminiKey: 'g-key');
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);

    test('画像と指示を送り、顔の枠を受け取る', () async {
      late Map<String, dynamic> sent;
      late http.Request req;
      final client = MockClient((r) async {
        req = r;
        sent = jsonDecode(r.body) as Map<String, dynamic>;
        return http.Response.bytes(utf8.encode(geminiText('{"found": true, "box_2d": [100, 300, 400, 600]}')), 200);
      });
      final rect = await GeminiFaceLocator(config, client: client).locate(jpeg);
      expect(rect, isNotNull);
      expect(rect!.left, closeTo(0.3, 1e-9));
      expect(req.headers['x-goog-api-key'], 'g-key');
      final parts = sent['contents'][0]['parts'] as List;
      expect(parts[0]['inlineData']['mimeType'], 'image/jpeg');
      expect(base64Decode(parts[0]['inlineData']['data'] as String), jpeg);
    });

    test('顔がない・エラー・壊れた応答は null（落ちない）', () async {
      Future<Rect?> run(http.Response res) =>
          GeminiFaceLocator(config, client: MockClient((_) async => res)).locate(jpeg);
      expect(await run(http.Response.bytes(utf8.encode(geminiText('{"found": false}')), 200)), isNull);
      expect(await run(http.Response('{"error":{}}', 429)), isNull);
      expect(await run(http.Response.bytes(utf8.encode(geminiText('顔はありません')), 200)), isNull);
    });

    test('```json で囲まれていても読む', () {
      final r = GeminiFaceLocator.parseResponse(geminiText('```json\n{"found":true,"box_2d":[0,0,500,500]}\n```'));
      expect(r, isNotNull);
    });

    test('PNG を見分ける', () {
      expect(GeminiFaceLocator.mimeOf(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0])), 'image/png');
      expect(GeminiFaceLocator.mimeOf(jpeg), 'image/jpeg');
    });
  });
}
