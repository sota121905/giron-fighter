import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../logic/face_crop.dart';
import 'face_locator.dart';
import 'photo_normalizer_stub.dart' if (dart.library.js_interop) 'photo_normalizer_web.dart' as impl;

/// 選んだ写真を、アプリで確実に表示できる形にそろえる。
///
/// Web では、ブラウザの画像デコーダ（ImageDecoder API）が一部の写真（スマホの JPEG など）で
/// 「Failed to retrieve track metadata」と失敗することがある。そこで一度 `<img>` で読み込み、
/// canvas で縮小して JPEG に描き直す（スマホ写真の向き（EXIF）もこのとき反映される）。
/// 最後に実際にデコードできるか確かめ、だめなら null を返す。
Future<Uint8List?> normalizePhoto(Uint8List bytes, {int maxSize = 512}) async {
  final normalized = await impl.normalize(bytes, maxSize);
  if (normalized == null) return null;
  try {
    final codec = await ui.instantiateImageCodec(normalized, targetWidth: 64);
    (await codec.getNextFrame()).image.dispose();
    codec.dispose();
    return normalized;
  } catch (_) {
    return null;
  }
}

/// [bytes] を正方形に切り抜いて PNG にする。範囲は画像の大きさを受け取る [pick] で決める。失敗したら null。
Future<Uint8List?> cropSquare(Uint8List bytes, Rect Function(Size image) pick, {int outSize = 384}) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final src = (await codec.getNextFrame()).image;
    codec.dispose();
    final rect = pick(Size(src.width.toDouble(), src.height.toDouble()));
    final out = math.min(outSize, rect.width.round()).clamp(16, outSize);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      src,
      rect,
      Rect.fromLTWH(0, 0, out.toDouble(), out.toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    final img = await recorder.endRecording().toImage(out, out);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    src.dispose();
    img.dispose();
    return data?.buffer.asUint8List();
  } catch (e) {
    debugPrint('crop photo failed: $e');
    return null;
  }
}

/// 写真をファイターの頭用に整える。[locator] があれば AI で顔を探し、顔を中心に切り抜く。
/// 戻り値の aiCentered は「AI で顔を見つけて合わせたか」。読めない写真なら null。
Future<({Uint8List bytes, bool aiCentered})?> preparePhoto(Uint8List raw, {FaceLocator? locator}) async {
  final bytes = await normalizePhoto(raw, maxSize: 1024);
  if (bytes == null) return null;
  final face = locator == null ? null : await locator.locate(bytes);
  final cropped = await cropSquare(
    bytes,
    (size) => face == null ? FaceCrop.centerSquare(size) : FaceCrop.squareAround(face, size),
  );
  return (bytes: cropped ?? bytes, aiCentered: face != null && cropped != null);
}
