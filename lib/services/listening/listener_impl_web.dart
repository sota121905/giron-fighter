import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'continuous_listener.dart';

ContinuousListener createListener() => WebContinuousListener();

// Chrome は webkit 接頭辞つきの名前でしか提供していない
@JS('webkitSpeechRecognition')
extension type _WebkitSpeechRecognition._(web.SpeechRecognition _) implements web.SpeechRecognition {
  external factory _WebkitSpeechRecognition();
}

/// Web 用。ブラウザの音声認識（Web Speech API）を continuous モードで動かし続け、
/// [silenceGap] 黙ったら、そこまでを1発言として返す。
class WebContinuousListener extends ContinuousListener {
  static const silenceGap = Duration(milliseconds: 1300);

  /// 認識結果が届くまでの遅れ。発言の開始時刻をこの分さかのぼって見積もる。
  static const recognitionLatency = Duration(milliseconds: 900);

  web.SpeechRecognition? _rec;
  bool _running = false;
  Timer? _silence;
  int _silenceExtensions = 0;

  final _finals = <String>[];
  final _consumed = <int>{};
  String _interim = '';
  DateTime? _segStart;
  DateTime? _lastResult;

  void Function(String)? _onPartial;
  void Function(HeardUtterance)? _onUtterance;
  void Function(String)? _onError;

  static bool get supported =>
      web.window.hasProperty('webkitSpeechRecognition'.toJS).toDart ||
      web.window.hasProperty('SpeechRecognition'.toJS).toDart;

  @override
  bool get isRunning => _running;

  @override
  Future<bool> start({
    required void Function(String text) onPartial,
    required void Function(HeardUtterance u) onUtterance,
    void Function(String message)? onError,
  }) async {
    if (!supported) return false;
    _onPartial = onPartial;
    _onUtterance = onUtterance;
    _onError = onError;
    final rec = _rec ??= _create();
    _running = true;
    _resetSegment();
    // 直前に止めたばかりだと「すでに開始している」エラーになることがあるので1回だけ待って再試行
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        rec.start();
        return true;
      } catch (e) {
        debugPrint('web speech start failed (attempt $attempt): $e');
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
    _running = false;
    return false;
  }

  web.SpeechRecognition _create() {
    final rec = _WebkitSpeechRecognition()
      ..continuous = true
      ..interimResults = true
      ..lang = 'ja-JP'
      ..maxAlternatives = 1;
    rec.onresult = _handleResult.toJS;
    rec.onerror = _handleError.toJS;
    rec.onend = _handleEnd.toJS;
    return rec;
  }

  void _handleResult(web.SpeechRecognitionEvent e) {
    final results = e.results;
    final interim = StringBuffer();
    for (var i = e.resultIndex; i < results.length; i++) {
      final r = results.item(i);
      final text = r.item(0).transcript;
      if (r.isFinal) {
        if (_consumed.add(i) && !muted) _finals.add(text);
      } else {
        interim.write(text);
      }
    }
    if (muted) {
      _resetSegment();
      return;
    }
    _interim = interim.toString();
    if (_finals.isEmpty && _interim.trim().isEmpty) return;

    final now = DateTime.now();
    _segStart ??= now.subtract(recognitionLatency);
    _lastResult = now;
    _onPartial?.call(_text);

    _silenceExtensions = 0;
    _silence?.cancel();
    _silence = Timer(silenceGap, _flush);
  }

  String get _text => (_finals.join() + _interim).trim();

  void _flush() {
    // まだ確定していない途中結果があれば、確定を少しだけ待つ
    if (_interim.trim().isNotEmpty && _silenceExtensions < 2) {
      _silenceExtensions++;
      _silence = Timer(const Duration(milliseconds: 600), _flush);
      return;
    }
    final text = _text;
    final start = _segStart;
    final end = _lastResult ?? DateTime.now();
    _resetSegment();
    _onPartial?.call('');
    if (text.isNotEmpty && start != null && !muted) {
      _onUtterance?.call(HeardUtterance(text: text, start: start, end: end));
    }
  }

  void _resetSegment() {
    _silence?.cancel();
    _finals.clear();
    _interim = '';
    _segStart = null;
    _lastResult = null;
  }

  void _handleError(web.SpeechRecognitionErrorEvent e) {
    final error = e.error;
    debugPrint('web speech error: $error');
    if (error == 'not-allowed' || error == 'service-not-allowed') {
      _running = false;
      _onError?.call('マイクの使用が許可されていません（ブラウザのアドレスバーから許可してください）');
    }
    // no-speech / network / aborted などは onend の再開に任せる
  }

  void _handleEnd(web.Event _) {
    // continuous でも一定時間で勝手に終わるので、動作中なら再開する
    if (_text.isNotEmpty) _flush();
    _consumed.clear();
    if (!_running) return;
    Timer(const Duration(milliseconds: 200), () {
      if (!_running) return;
      try {
        _rec?.start();
      } catch (e) {
        debugPrint('web speech restart failed: $e');
      }
    });
  }

  @override
  Future<void> stop() async {
    _running = false;
    _resetSegment();
    try {
      _rec?.abort();
    } catch (_) {}
  }
}
