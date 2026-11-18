import 'listener_impl_native.dart' if (dart.library.js_interop) 'listener_impl_web.dart' as impl;

/// 聞き取れた1発言。[start]/[end] はおおよその時刻（声の高さの解析に使う）。
class HeardUtterance {
  const HeardUtterance({required this.text, required this.start, required this.end});

  final String text;
  final DateTime start;
  final DateTime end;
}

/// マイクを聞き続け、話の切れ目ごとに1発言として返す。
abstract class ContinuousListener {
  /// 聞き取りを始める。使えなければ false。
  Future<bool> start({
    required void Function(String text) onPartial,
    required void Function(HeardUtterance u) onUtterance,
    void Function(String message)? onError,
  });

  Future<void> stop();

  bool get isRunning;

  /// true の間は聞こえたものを捨てる（実況の読み上げを拾わないため）。
  bool muted = false;
}

/// 実行環境に合った実装を返す（Web はブラウザの音声認識、Android は speech_to_text）。
ContinuousListener createContinuousListener() => impl.createListener();
