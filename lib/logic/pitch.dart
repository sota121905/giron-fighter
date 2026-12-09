import 'dart:math' as math;
import 'dart:typed_data';

/// 声の高さ（基本周波数 F0）を YIN 法で推定する。
///
/// 単純な自己相関より、倍・半分の高さに間違える（オクターブ誤り）ことが少ない。
/// 参考: de Cheveigné & Kawahara (2002) "YIN, a fundamental frequency estimator for speech and music"
class PitchDetector {
  const PitchDetector._();

  static const double minHz = 70;
  static const double maxHz = 400;

  /// これより小さい音量のフレームは無声とみなす。
  static const double silenceRms = 0.01;

  /// 正規化差分がこれより小さい最初の谷を周期とみなす（小さいほど厳しい）。
  static const double threshold = 0.15;

  /// どの谷もこれより大きければ「周期性がない（無声・雑音）」とみなす。
  static const double maxAperiodicity = 0.35;

  static double rms(Float32List x) {
    if (x.isEmpty) return 0;
    var s = 0.0;
    for (final v in x) {
      s += v * v;
    }
    return math.sqrt(s / x.length);
  }

  /// [samples] の F0 [Hz] を返す。無声・推定できないときは null。
  static double? detect(Float32List samples, double sampleRate) => analyze(samples, sampleRate)?.hz;

  /// F0 と、その確からしさ（0〜1、1 に近いほどきれいな周期）を返す。
  static ({double hz, double clarity})? analyze(Float32List samples, double sampleRate) {
    final n = samples.length;
    if (n < 64 || rms(samples) < silenceRms) return null;

    final minLag = math.max(2, (sampleRate / maxHz).floor());
    var maxLag = (sampleRate / minHz).ceil();
    // 窓（比べる長さ）は最低でも最大周期ぶん確保する
    if (maxLag > n ~/ 2) maxLag = n ~/ 2;
    if (maxLag <= minLag + 2) return null;
    // τ は maxLag+1 まで使うので、j+τ が n を超えないように
    final w = n - maxLag - 1;

    // 差分関数 d(τ) と累積平均正規化差分 d'(τ)
    final d = Float64List(maxLag + 2);
    for (var tau = 1; tau <= maxLag + 1; tau++) {
      var s = 0.0;
      for (var j = 0; j < w; j++) {
        final diff = samples[j] - samples[j + tau];
        s += diff * diff;
      }
      d[tau] = s;
    }
    final cmnd = Float64List(maxLag + 2)..[0] = 1;
    var running = 0.0;
    for (var tau = 1; tau <= maxLag + 1; tau++) {
      running += d[tau];
      cmnd[tau] = running == 0 ? 1 : d[tau] * tau / running;
    }

    // しきい値を下回る最初の谷。なければ全体の最小
    var tau = -1;
    for (var t = minLag; t <= maxLag; t++) {
      if (cmnd[t] < threshold) {
        while (t + 1 <= maxLag && cmnd[t + 1] < cmnd[t]) {
          t++;
        }
        tau = t;
        break;
      }
    }
    if (tau < 0) {
      var best = minLag;
      for (var t = minLag + 1; t <= maxLag; t++) {
        if (cmnd[t] < cmnd[best]) best = t;
      }
      if (cmnd[best] > maxAperiodicity) return null;
      tau = best;
    }

    // 放物線補間で谷の位置を細かく求める
    var refined = tau.toDouble();
    if (tau > 1 && tau < maxLag + 1) {
      final a = cmnd[tau - 1], b = cmnd[tau], c = cmnd[tau + 1];
      final denom = a - 2 * b + c;
      if (denom.abs() > 1e-12) refined = tau + 0.5 * (a - c) / denom;
    }
    final hz = sampleRate / refined;
    if (hz < minHz * 0.95 || hz > maxHz * 1.05) return null;
    return (hz: hz, clarity: (1 - cmnd[tau]).clamp(0.0, 1.0));
  }

  /// 中央値。空なら null。
  static double? median(Iterable<double> values) {
    final list = values.toList()..sort();
    if (list.isEmpty) return null;
    final mid = list.length ~/ 2;
    return list.length.isOdd ? list[mid] : (list[mid - 1] + list[mid]) / 2;
  }
}
