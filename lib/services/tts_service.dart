import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// 実況の読み上げ。失敗しても例外を外に出さない（デモを止めない）。
class TtsService {
  TtsService({FlutterTts? tts}) : _tts = tts;

  FlutterTts? _tts;
  Future<void>? _init;
  int _token = 0;

  /// 読み上げ中か。マイクが読み上げの声を拾わないよう、聞き取り側がこれを見る。
  final speaking = ValueNotifier<bool>(false);

  /// 読み終わってから聞き取りを再開するまでの余白（残響対策）。
  static const tail = Duration(milliseconds: 500);

  Future<void> _ensureInit() => _init ??= _doInit();

  Future<void> _doInit() async {
    try {
      final tts = _tts ??= FlutterTts();
      await tts.setLanguage('ja-JP');
      // Web は 1.0、Android は 0.5 が標準の速さ。実況なので少し速めにする
      await tts.setSpeechRate(kIsWeb ? 1.2 : 0.6);
      await tts.setPitch(1.15);
      await tts.setVolume(1.0);
      await tts.awaitSpeakCompletion(true);
    } catch (e) {
      debugPrint('TTS init failed: $e');
    }
  }

  /// 前の読み上げを止めて [text] を読む。読み終わるまで待つ。
  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    final token = ++_token;
    speaking.value = true;
    try {
      await _ensureInit();
      await _tts?.stop();
      await _tts?.speak(text);
    } catch (e) {
      debugPrint('TTS speak failed: $e');
    } finally {
      await Future<void>.delayed(tail);
      // 次の読み上げが始まっていなければ解除
      if (token == _token) speaking.value = false;
    }
  }

  Future<void> stop() async {
    _token++;
    try {
      await _tts?.stop();
    } catch (_) {}
    speaking.value = false;
  }
}
