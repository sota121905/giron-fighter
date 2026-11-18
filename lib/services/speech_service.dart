import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// 押している間だけ聞き取る（プッシュ・トゥ・トーク）ための音声認識ラッパー。
///
/// Android は無音が続くと端末側で勝手に認識を止めるので、ボタンを押している間は
/// 自動で聞き取りを再開し、文字をつなげていく。
class SpeechService {
  SpeechService({SpeechToText? speech}) : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;

  bool _initialized = false;
  bool _available = false;
  String? _localeId;
  String? lastError;

  bool _holding = false;
  String _committed = '';
  String _current = '';
  void Function(String text)? _onText;
  Completer<void>? _finalCompleter;

  bool get isAvailable => _available;

  /// 初回だけマイク権限の確認と初期化をする。使えなければ false。
  Future<bool> init() async {
    if (_initialized) return _available;
    _initialized = true;
    try {
      _available = await _speech.initialize(
        onError: (e) {
          lastError = e.errorMsg;
          debugPrint('speech error: ${e.errorMsg} permanent=${e.permanent}');
        },
        onStatus: _onStatus,
      );
      if (_available) {
        final ids = (await _speech.locales()).map((l) => l.localeId);
        _localeId = ids.firstWhere(
          (id) => id.toLowerCase().startsWith('ja'),
          orElse: () => 'ja_JP',
        );
      }
    } catch (e) {
      lastError = e.toString();
      _available = false;
    }
    return _available;
  }

  /// 聞き取りを開始する。途中経過は [onText] に届く。
  Future<bool> start({required void Function(String text) onText}) async {
    _holding = true;
    _committed = '';
    _current = '';
    if (!await init()) {
      _holding = false;
      return false;
    }
    // 初期化（権限ダイアログなど）の間にボタンが離された
    if (!_holding) return true;
    _onText = onText;
    lastError = null;
    await _listen();
    // listen 開始までの間に離されたら、取り残さないよう止める
    if (!_holding && _speech.isListening) await _speech.stop();
    return true;
  }

  /// 聞き取りを止めて、確定した全文を返す。
  Future<String> stop() async {
    _holding = false;
    if (_speech.isListening) {
      _finalCompleter = Completer<void>();
      await _speech.stop();
      // 最後の確定結果を少しだけ待つ（プラグイン側も最大2秒で確定させる）
      await _finalCompleter!.future.timeout(const Duration(milliseconds: 2500), onTimeout: () {});
      _finalCompleter = null;
    }
    final text = _fullText.trim();
    _onText = null;
    return text;
  }

  Future<void> cancel() async {
    _holding = false;
    _onText = null;
    await _speech.cancel();
  }

  String get _fullText => [_committed, _current].where((s) => s.isNotEmpty).join(' ');

  Future<void> _listen() async {
    try {
      await _speech.listen(
        onResult: _onResult,
        listenOptions: SpeechListenOptions(
          localeId: _localeId,
          listenMode: ListenMode.dictation,
          partialResults: true,
          cancelOnError: false,
          listenFor: const Duration(seconds: 60),
          pauseFor: const Duration(seconds: 8),
        ),
      );
    } catch (e) {
      lastError = e.toString();
    }
  }

  void _onResult(SpeechRecognitionResult r) {
    _current = r.recognizedWords;
    _onText?.call(_fullText);
    if (r.finalResult) {
      _commitCurrent();
      _finalCompleter?.complete();
      _finalCompleter = null;
    }
  }

  void _commitCurrent() {
    if (_current.isEmpty) return;
    _committed = _fullText;
    _current = '';
  }

  void _onStatus(String status) {
    if (status == SpeechToText.doneStatus) {
      _commitCurrent();
      if (_finalCompleter != null && !_finalCompleter!.isCompleted) {
        _finalCompleter!.complete();
        _finalCompleter = null;
      }
      // まだ押されているのに端末が止めた → 聞き取りを再開
      if (_holding) {
        Future<void>.delayed(const Duration(milliseconds: 100), () {
          if (_holding && !_speech.isListening) _listen();
        });
      }
    }
  }
}
