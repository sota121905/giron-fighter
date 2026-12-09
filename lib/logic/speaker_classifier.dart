import 'dart:math' as math;

import '../models/side.dart';
import 'pitch.dart';

double _log2(double hz) => math.log(hz) / math.ln2;

/// 1人分の声の特徴。高さは対数（オクターブ）で持つ。
class VoiceProfile {
  const VoiceProfile({required this.center, required this.spread, this.frames = 0});

  /// 登録した声の高さから作る。有声のフレームが [minFrames] 未満なら null。
  ///
  /// 中心は中央値、ばらつきは MAD（中央値からのずれの中央値）×1.4826 で、
  /// 外れ値（倍・半分の高さの誤推定など）に引っぱられにくくしている。
  static VoiceProfile? fromPitches(Iterable<double> hz) {
    final logs = [for (final h in hz) if (h > 0) _log2(h)];
    if (logs.length < minFrames) return null;
    final center = PitchDetector.median(logs)!;
    final mad = PitchDetector.median([for (final l in logs) (l - center).abs()])!;
    return VoiceProfile(
      center: center,
      spread: (mad * 1.4826).clamp(minSpread, maxSpread),
      frames: logs.length,
    );
  }

  /// 登録に必要な有声フレーム数（60ms 間隔で約0.6秒分）。
  static const int minFrames = 10;

  /// ばらつきの下限・上限（オクターブ）。下限がないと、登録時に単調に読んだ人を外れと誤る。
  /// 登録は読み上げなので、議論中より声の上下が小さくなりがち。下限を高めにしておく。
  static const double minSpread = 0.08;
  static const double maxSpread = 0.3;

  /// log2(Hz)。
  final double center;

  /// 標準偏差相当（オクターブ）。
  final double spread;
  final int frames;

  double get hz => math.pow(2, center).toDouble();

  /// 判定で確かに本人だった発言の高さに、少しだけ寄せる（声の調子の変化に追従する）。
  VoiceProfile adaptTo(double log2Hz, {double rate = 0.15}) =>
      VoiceProfile(center: center + (log2Hz - center) * rate, spread: spread, frames: frames);

  /// 中心からのずれ（ばらつき何個分か）。
  double zScore(double log2Hz) => (log2Hz - center) / spread;

  /// 正規分布としての対数尤度（定数項は省略）。
  double logLikelihood(double log2Hz) {
    final z = zScore(log2Hz);
    return -0.5 * z * z - math.log(spread);
  }

  @override
  String toString() => 'VoiceProfile(${hz.toStringAsFixed(0)}Hz ±${(spread * 1200).toStringAsFixed(0)}cent, n=$frames)';
}

/// 1発言の判別結果。
class SpeakerDecision {
  const SpeakerDecision({required this.side, required this.confidence, required this.frames, required this.medianLog2});

  /// 判別できなければ null（交互ターンにまかせる）。
  final Side? side;

  /// 1フレームあたりの対数尤度比の平均（絶対値）。大きいほど確か。
  final double confidence;

  /// 使った有声フレーム数。
  final int frames;

  /// 発言全体の高さの中央値（log2 Hz）。プロフィールの追従に使う。
  final double? medianLog2;

  /// プロフィールを寄せてよいほど確かか。
  bool get isSure => side != null && confidence >= SpeakerClassifier.sureConfidence && frames >= 5;
}

/// 登録した2人の声と比べて、どちらが話したかを推定する。
///
/// 発言中の有声フレームごとに「どちらの声らしいか」（対数尤度比）を出して合計する。
/// 中央値1つで比べるより、2人の声が混ざったり誤推定が混じったりしても崩れにくい。
class SpeakerClassifier {
  const SpeakerClassifier._();

  /// 登録した声の高さがこれ（オクターブ）未満しか違わない2人は判別しない。約1.4半音。
  static const double minProfileGapOctaves = 0.08;

  /// 判別に使う最低フレーム数。
  static const int minFrames = 3;

  /// 1フレームの対数尤度比の上限（外れ値1つで決まらないように）。
  static const double frameClamp = 3;

  /// 2人のどちらからもこれ（ばらつき何個分）以上離れたフレームは「どちらとも言えない」として使わない。
  /// （2人の中間の高さや、雑音・別の人の声で、遠い方より「まだ近い」方に票が入るのを防ぐ）
  static const double outlierZ = 4;

  /// 平均の対数尤度比がこれ未満なら「判別できない」。
  static const double minConfidence = 0.35;

  /// これ以上なら確かとみなしてプロフィールを寄せる。
  static const double sureConfidence = 1.2;

  /// 2人の声の高さの差が判別に足りるか。
  static bool profilesDistinguishable(VoiceProfile left, VoiceProfile right) =>
      (left.center - right.center).abs() >= minProfileGapOctaves;

  /// 2人の判別しやすさ（分布の重なりの少なさ、d'）。目安：1.5 以上なら判別しやすい。
  static double separability(VoiceProfile left, VoiceProfile right) =>
      (left.center - right.center).abs() /
      math.sqrt((left.spread * left.spread + right.spread * right.spread) / 2);

  /// 発言中の声の高さ [pitchesHz]（有声フレームのみ）から、どちらが話したかを決める。
  static SpeakerDecision classifyFrames({
    required List<double> pitchesHz,
    required VoiceProfile? left,
    required VoiceProfile? right,
  }) {
    final logs = [for (final h in pitchesHz) if (h > 0) _log2(h)];
    final median = PitchDetector.median(logs);
    SpeakerDecision none([double conf = 0]) =>
        SpeakerDecision(side: null, confidence: conf, frames: logs.length, medianLog2: median);

    if (left == null || right == null || !profilesDistinguishable(left, right)) return none();

    var sum = 0.0;
    var used = 0;
    for (final l in logs) {
      if (left.zScore(l).abs() > outlierZ && right.zScore(l).abs() > outlierZ) continue;
      final llr = left.logLikelihood(l) - right.logLikelihood(l);
      sum += llr.clamp(-frameClamp, frameClamp);
      used++;
    }
    if (used < minFrames) return SpeakerDecision(side: null, confidence: 0, frames: used, medianLog2: median);
    final mean = sum / used;
    if (mean.abs() < minConfidence) {
      return SpeakerDecision(side: null, confidence: mean.abs(), frames: used, medianLog2: median);
    }
    return SpeakerDecision(
      side: mean > 0 ? Side.left : Side.right,
      confidence: mean.abs(),
      frames: used,
      medianLog2: median,
    );
  }
}
