import '../models/judge_result.dart';
import '../models/move_type.dart';

/// 判定に渡す過去の発言1件。
class HistoryEntry {
  const HistoryEntry({required this.speakerName, required this.text, this.move});

  final String speakerName;
  final String text;
  final MoveType? move;
}

/// 判定の入力。
class JudgeRequest {
  const JudgeRequest({
    required this.topic,
    required this.speakerName,
    required this.opponentName,
    required this.text,
    this.history = const [],
    this.speakerPreviousTexts = const [],
  });

  final String topic;
  final String speakerName;
  final String opponentName;
  final String text;

  /// 直前数回の発言（古い順）。
  final List<HistoryEntry> history;

  /// 発言者自身の過去の発言（繰り返し判定用、古い順）。
  final List<String> speakerPreviousTexts;

  /// 直前の発言が相手のものか。
  bool get lastWasOpponent => history.isNotEmpty && history.last.speakerName == opponentName;
}

/// 発言を判定するサービス。LLM 版とオフライン版を差し替えられる。
abstract class JudgeService {
  Future<JudgeResult> judge(JudgeRequest request);
}
