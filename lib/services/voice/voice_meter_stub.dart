import 'voice_meter.dart';

VoiceMeter createVoiceMeter() => UnsupportedVoiceMeter();

/// Web 以外では声の高さを測らない。
class UnsupportedVoiceMeter extends VoiceMeter {
  @override
  bool get supported => false;
  @override
  bool get isRunning => false;
  @override
  double get level => 0;
  @override
  List<PitchFrame> get frames => const [];
  @override
  Future<bool> start() async => false;
  @override
  void stop() {}
}
