import 'dart:typed_data';

/// Android など：image_picker が縮小・再エンコード済みなのでそのまま使う。
Future<Uint8List?> normalize(Uint8List bytes, int maxSize) async => bytes;
