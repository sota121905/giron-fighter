import 'dart:math' as math;
import 'dart:ui' show Rect, Size;

/// 写真の中の顔の位置から、ファイターの頭にする正方形の切り抜き範囲を決める（Flutter の描画に依存しない）。
class FaceCrop {
  const FaceCrop._();

  /// 顔の枠に対して、切り抜く正方形を何倍にするか（髪・あご・少しの余白が入る）。
  static const double zoom = 1.5;

  /// 顔の枠の高さに対して、中心をどれだけ上にずらすか（AI の枠は眉〜あごのことが多く、髪が切れやすい）。
  static const double lift = 0.08;

  /// Gemini の `box_2d`（[ymin, xmin, ymax, xmax]、画像の縦横を 0〜1000 に正規化）を 0〜1 の Rect にする。
  /// 形がおかしい・小さすぎる枠は null。
  static Rect? fromBox2d(Object? box) {
    if (box is! List || box.length != 4) return null;
    final v = [for (final e in box) e is num ? e.toDouble() : double.nan];
    if (v.any((e) => e.isNaN)) return null;
    final ymin = v[0].clamp(0, 1000) / 1000, xmin = v[1].clamp(0, 1000) / 1000;
    final ymax = v[2].clamp(0, 1000) / 1000, xmax = v[3].clamp(0, 1000) / 1000;
    final r = Rect.fromLTRB(xmin, ymin, xmax, ymax);
    // 幅・高さが画像の 3% 未満なら誤検出とみなす
    if (r.width < 0.03 || r.height < 0.03) return null;
    return r;
  }

  /// 顔の枠 [face]（0〜1）を中心にした正方形の切り抜き範囲（ピクセル）を返す。画像からはみ出さない。
  static Rect squareAround(Rect face, Size image) {
    final fw = face.width * image.width, fh = face.height * image.height;
    final cx = face.center.dx * image.width;
    final cy = face.center.dy * image.height - fh * lift;
    final side = math.min(math.max(fw, fh) * zoom, math.min(image.width, image.height));
    final left = (cx - side / 2).clamp(0.0, image.width - side);
    final top = (cy - side / 2).clamp(0.0, image.height - side);
    return Rect.fromLTWH(left, top, side, side);
  }

  /// AI を使わないときの切り抜き：中央の正方形（縦長の写真は顔が上にあることが多いので少し上寄り）。
  static Rect centerSquare(Size image) {
    final side = math.min(image.width, image.height);
    final top = image.height > image.width ? (image.height - side) * 0.3 : (image.height - side) / 2;
    return Rect.fromLTWH((image.width - side) / 2, top, side, side);
  }
}
