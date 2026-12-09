import 'dart:typed_data';
import 'dart:ui' as ui;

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
