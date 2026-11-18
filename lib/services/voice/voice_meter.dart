import '../../logic/pitch.dart';
import 'voice_meter_stub.dart' if (dart.library.js_interop) 'voice_meter_web.dart' as impl;

/// 一定間隔で測った音量と声の高さ。
class PitchFrame {
  const PitchFrame(this.time, this.pitch, this.level);
  final DateTime time;
  final double? pitch;
  final double level;
}

/// マイクの音量と声の高さを測り続ける。話者の判別に使う。
/// Web だけで動く（Android は音声認識がマイクを専有するため使えない）。
abstract class VoiceMeter {
  bool get supported;
  bool get isRunning;

  /// 現在の音量（0〜1 くらい）。
  double get level;

  Future<bool> start();
  void stop();

  /// 直近の記録。古い順。
  List<PitchFrame> get frames;

  /// [from]〜[to] の有声フレームの声の高さの中央値。
  double? medianPitch(DateTime from, DateTime to) => PitchDetector.median(
        frames
            .where((f) => f.pitch != null && !f.time.isBefore(from) && !f.time.isAfter(to))
            .map((f) => f.pitch!),
      );
}

VoiceMeter createVoiceMeter() => impl.createVoiceMeter();
