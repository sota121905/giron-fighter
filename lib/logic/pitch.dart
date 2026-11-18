import 'dart:math' as math;
import 'dart:typed_data';

/// 声の高さ（基本周波数 F0）を自己相関で推定する。
class PitchDetector {
  const PitchDetector._();

  static const double minHz = 70;
  static const double maxHz = 400;

  /// これより小さい音量のフレームは無声とみなす。
  static const double silenceRms = 0.01;

  static double rms(Float32List x) {
    if (x.isEmpty) return 0;
    var s = 0.0;
    for (final v in x) {
      s += v * v;
    }
    return math.sqrt(s / x.length);
  }

  /// [samples] の F0 [Hz] を返す。無声・推定できないときは null。
  static double? detect(Float32List samples, double sampleRate) {
    final n = samples.length;
    if (n < 64 || rms(samples) < silenceRms) return null;

    final minLag = (sampleRate / maxHz).floor();
    final maxLag = math.min((sampleRate / minHz).ceil(), n - 1);
    if (maxLag <= minLag) return null;

    // 平均を引いておく
    var mean = 0.0;
    for (final v in samples) {
      mean += v;
    }
    mean /= n;

    double corr(int lag) {
      var s = 0.0;
      for (var i = 0; i + lag < n; i++) {
        s += (samples[i] - mean) * (samples[i + lag] - mean);
      }
      return s;
    }

    var energy = 0.0;
    for (final v in samples) {
      energy += (v - mean) * (v - mean);
    }
    if (energy <= 0) return null;

    var bestLag = -1;
    var best = 0.0;
    for (var lag = minLag; lag <= maxLag; lag++) {
      final c = corr(lag) / energy;
      if (c > best) {
        best = c;
        bestLag = lag;
      }
    }
    // 周期性が弱ければ無声
    if (bestLag < 0 || best < 0.3) return null;

    // 倍周期を拾ってオクターブ下に誤る（半分の周波数を返す）のを防ぐ：
    // 半分のラグでも十分相関が高ければそちらを採る
    final half = (bestLag / 2).round();
    if (half >= minLag && corr(half) / energy > best * 0.85) bestLag = half;

    return sampleRate / bestLag;
  }

  /// 中央値。空なら null。
  static double? median(Iterable<double> values) {
    final list = values.toList()..sort();
    if (list.isEmpty) return null;
    final mid = list.length ~/ 2;
    return list.length.isOdd ? list[mid] : (list[mid - 1] + list[mid]) / 2;
  }
}
