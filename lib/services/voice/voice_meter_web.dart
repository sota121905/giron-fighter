import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import '../../logic/pitch.dart';
import 'voice_meter.dart';

VoiceMeter createVoiceMeter() => WebVoiceMeter();

/// getUserMedia + AnalyserNode でマイクの波形を取り、声の高さを測る。
class WebVoiceMeter extends VoiceMeter {
  static const interval = Duration(milliseconds: 60);
  static const keep = Duration(seconds: 40);
  static const fftSize = 2048;

  web.AudioContext? _ctx;
  web.MediaStream? _stream;
  web.AnalyserNode? _analyser;
  Timer? _timer;
  final _frames = <PitchFrame>[];
  final _buf = Float32List(fftSize);
  double _level = 0;

  @override
  bool get supported => true;

  @override
  bool get isRunning => _timer != null;

  @override
  double get level => _level;

  @override
  List<PitchFrame> get frames => _frames;

  @override
  Future<bool> start() async {
    if (_timer != null) {
      await _ctx?.resume().toDart;
      return true;
    }
    try {
      final constraints = web.MediaStreamConstraints(
        audio: {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true}.jsify()!,
      );
      final stream = await web.window.navigator.mediaDevices.getUserMedia(constraints).toDart;
      final ctx = web.AudioContext();
      await ctx.resume().toDart;
      final analyser = ctx.createAnalyser()..fftSize = fftSize;
      ctx.createMediaStreamSource(stream).connect(analyser);
      _ctx = ctx;
      _stream = stream;
      _analyser = analyser;
      _timer = Timer.periodic(interval, (_) => _tick());
      return true;
    } catch (e) {
      debugPrint('voice meter start failed: $e');
      return false;
    }
  }

  void _tick() {
    final analyser = _analyser;
    final ctx = _ctx;
    if (analyser == null || ctx == null) return;
    final js = _buf.toJS;
    analyser.getFloatTimeDomainData(js);
    final data = js.toDart;

    // 半分に間引いて計算量を減らす（声の高さには十分）
    final half = Float32List(data.length ~/ 2);
    for (var i = 0; i < half.length; i++) {
      half[i] = (data[i * 2] + data[i * 2 + 1]) / 2;
    }
    final rms = PitchDetector.rms(half);
    _level = (rms * 8).clamp(0.0, 1.0);
    final pitch = PitchDetector.detect(half, ctx.sampleRate / 2);

    final now = DateTime.now();
    _frames.add(PitchFrame(now, pitch, rms));
    final cutoff = now.subtract(keep);
    while (_frames.isNotEmpty && _frames.first.time.isBefore(cutoff)) {
      _frames.removeAt(0);
    }
  }

  @override
  void stop() {
    _timer?.cancel();
    _timer = null;
    final tracks = _stream?.getTracks().toDart ?? const <web.MediaStreamTrack>[];
    for (final t in tracks) {
      t.stop();
    }
    _ctx?.close();
    _ctx = null;
    _stream = null;
    _analyser = null;
    _level = 0;
  }
}
