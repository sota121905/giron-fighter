import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// `<img>` で読み込んで canvas に描き直し、JPEG のバイト列にする。読めない形式なら null。
Future<Uint8List?> normalize(Uint8List bytes, int maxSize) async {
  final url = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS));
  try {
    final img = web.HTMLImageElement();
    final loaded = Completer<bool>();
    img.addEventListener('load', ((web.Event _) {
      if (!loaded.isCompleted) loaded.complete(true);
    }).toJS);
    img.addEventListener('error', ((web.Event _) {
      if (!loaded.isCompleted) loaded.complete(false);
    }).toJS);
    img.src = url;
    final ok = await loaded.future.timeout(const Duration(seconds: 10), onTimeout: () => false);
    final w = img.naturalWidth, h = img.naturalHeight;
    if (!ok || w == 0 || h == 0) return null;

    final scale = math.min(1.0, maxSize / math.max(w, h));
    final cw = math.max(1, (w * scale).round()), ch = math.max(1, (h * scale).round());
    final canvas = web.HTMLCanvasElement()
      ..width = cw
      ..height = ch;
    final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D;
    ctx.drawImage(img, 0, 0, cw, ch);
    final dataUrl = canvas.toDataURL('image/jpeg', 0.9.toJS);
    final comma = dataUrl.indexOf(',');
    if (comma < 0) return null;
    return base64Decode(dataUrl.substring(comma + 1));
  } catch (e) {
    debugPrint('normalize photo failed: $e');
    return null;
  } finally {
    web.URL.revokeObjectURL(url);
  }
}
