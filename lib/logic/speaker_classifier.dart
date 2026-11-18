import 'dart:math' as math;

import '../models/side.dart';

/// 登録した2人の声の高さと比べて、どちらが話したかを推定する。
class SpeakerClassifier {
  const SpeakerClassifier._();

  /// 2人への距離の差がこれ（オクターブ）未満なら「判別できない」。
  static const double minMarginOctaves = 0.07;

  /// 登録した声の高さがこれ（オクターブ）未満しか違わない2人は判別しない。
  static const double minProfileGapOctaves = 0.1;

  static double _octaves(double a, double b) => (math.log(a / b) / math.ln2).abs();

  /// 2人の声の高さの差が判別に足りるか。
  static bool profilesDistinguishable(double left, double right) =>
      _octaves(left, right) >= minProfileGapOctaves;

  /// [pitch] がどちらの声に近いか。判別できなければ null。
  static Side? classify({
    required double? pitch,
    required double? leftProfile,
    required double? rightProfile,
  }) {
    if (pitch == null || leftProfile == null || rightProfile == null) return null;
    if (pitch <= 0 || leftProfile <= 0 || rightProfile <= 0) return null;
    if (!profilesDistinguishable(leftProfile, rightProfile)) return null;
    final dl = _octaves(pitch, leftProfile);
    final dr = _octaves(pitch, rightProfile);
    if ((dl - dr).abs() < minMarginOctaves) return null;
    return dl < dr ? Side.left : Side.right;
  }
}
