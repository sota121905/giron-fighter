import '../logic/offline_rules.dart';
import '../models/judge_result.dart';
import 'judge_service.dart';

/// オフライン判定。ネットワークを使わず即座に返す。
class OfflineJudgeService implements JudgeService {
  OfflineJudgeService({OfflineRules? rules}) : _rules = rules ?? OfflineRules();

  final OfflineRules _rules;

  @override
  Future<JudgeResult> judge(JudgeRequest request) async {
    // 演出の間をつくるため少しだけ待つ
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return _rules.judge(request);
  }

  /// 待ち時間なしの同期版（フォールバック用）。
  JudgeResult judgeNow(JudgeRequest request) => _rules.judge(request);
}
