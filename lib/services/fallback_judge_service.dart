import 'dart:async';

import '../models/judge_result.dart';
import 'judge_service.dart';
import 'offline_judge_service.dart';

/// まず [primary]（LLM）を試し、失敗・タイムアウトならオフライン判定を返す。
/// デモ中に絶対に止まらないための安全網。
class FallbackJudgeService implements JudgeService {
  FallbackJudgeService({
    required this.primary,
    required this.fallback,
    required this.timeout,
    this.onFallback,
  });

  final JudgeService primary;
  final OfflineJudgeService fallback;
  final Duration timeout;

  /// フォールバックしたときに理由を通知する（画面にトーストを出すなど）。
  final void Function(Object error)? onFallback;

  @override
  Future<JudgeResult> judge(JudgeRequest request) async {
    try {
      return await primary.judge(request).timeout(timeout);
    } catch (e) {
      onFallback?.call(e);
      return fallback.judgeNow(request);
    }
  }
}
