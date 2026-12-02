import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'continuous_listener.dart';

ContinuousListener createListener() => NativeContinuousListener();

/// Android 用。端末の音声認識は1回の聞き取りが黙ると終わるので、
/// 1回の聞き取り＝1発言として扱い、終わるたびに聞き取りを再開する。
class NativeContinuousListener extends ContinuousListener {
  NativeContinuousListener({SpeechToText? speech}) : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;
  bool _running = false;
  bool _initialized = false;
  String? _localeId;
  DateTime? _segStart;
  String _current = '';
  bool _emitted = false;
  Timer? _restart;

  void Function(String)? _onPartial;
  void Function(HeardUtterance)? _onUtterance;
  void Function(String)? _onError;

  @override
  bool get isRunning => _running;

  @override
  Future<bool> start({
    required void Function(String text) onPartial,
    required void Function(HeardUtterance u) onUtterance,
    void Function(String message)? onError,
  }) async {
    _onPartial = onPartial;
    _onUtterance = onUtterance;
    _onError = onError;
    if (!_initialized) {
      _initialized = true;
      try {
        final ok = await _speech.initialize(
            onStatus: _onStatus,
            onError: (e) {
              debugPrint('speech error: ${e.errorMsg}');
              if (e.errorMsg.contains('permission')) {
                _running = false;
                _onError?.call('マイクの使用が許可されていません');
              } else {
                _scheduleRestart();
              }
            });
        if (!ok) return false;
        final ids = (await _speech.locales()).map((l) => l.localeId);
        _localeId = ids.firstWhere((id) => id.toLowerCase().startsWith('ja'), orElse: () => 'ja_JP');
      } catch (e) {
        debugPrint('speech init failed: $e');
        return false;
      }
    }
    if (!_speech.isAvailable) return false;
    _running = true;
    await _listenOnce();
    return true;
  }

  Future<void> _listenOnce() async {
    if (!_running || _speech.isListening) return;
    _segStart = null;
    _current = '';
    _emitted = false;
    try {
      await _speech.listen(
        onResult: _onResult,
        listenOptions: SpeechListenOptions(
          localeId: _localeId,
          listenMode: ListenMode.dictation,
          partialResults: true,
          cancelOnError: false,
          listenFor: const Duration(seconds: 60),
          pauseFor: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      debugPrint('listen failed: $e');
      _scheduleRestart();
    }
  }

  void _onResult(SpeechRecognitionResult r) {
    if (muted) {
      _current = '';
      _segStart = null;
      return;
    }
    _segStart ??= DateTime.now();
    _current = r.recognizedWords;
    _onPartial?.call(_current);
    if (r.finalResult) _emit();
  }

  void _emit() {
    if (_emitted) return;
    _emitted = true;
    final text = _current.trim();
    if (text.isNotEmpty && !muted) {
      _onUtterance?.call(HeardUtterance(
        text: text,
        start: _segStart ?? DateTime.now(),
        end: DateTime.now(),
      ));
    }
    _onPartial?.call('');
  }

  void _onStatus(String status) {
    if (status == SpeechToText.doneStatus || status == SpeechToText.notListeningStatus) {
      if (_current.isNotEmpty) _emit();
      _scheduleRestart();
    }
  }

  void _scheduleRestart() {
    if (!_running) return;
    _restart?.cancel();
    _restart = Timer(const Duration(milliseconds: 250), _listenOnce);
  }

  @override
  Future<void> stop() async {
    _running = false;
    _restart?.cancel();
    try {
      await _speech.cancel();
    } catch (_) {}
  }
}
