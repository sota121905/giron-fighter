import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic/damage_calculator.dart';
import '../models/battle_state.dart';
import '../models/judge_result.dart';
import '../models/move_type.dart';
import '../models/side.dart';
import '../services/judge_service.dart';
import 'service_providers.dart';

final battleControllerProvider = NotifierProvider<BattleController, BattleState>(BattleController.new);

/// 録音を止めたときの結果。
enum RecordingOutcome {
  /// 文字起こしできて判定に回した。
  submitted,

  /// 何も聞き取れなかった（テキスト入力を促す）。
  empty,

  /// 音声認識が使えない（テキスト入力を促す）。
  unavailable,

  /// 状態が合わず無視した。
  ignored,
}

class BattleController extends Notifier<BattleState> {
  /// 判定に渡す直前の発言の数。
  static const historyLength = 6;

  /// バトルをやり直したとき、前のバトルの判定結果を捨てるための番号。
  int _session = 0;

  @override
  BattleState build() => BattleState.initial();

  void start({
    required String topic,
    required String leftName,
    required String rightName,
  }) {
    _session++;
    state = BattleState.initial(
      topic: topic,
      leftName: leftName,
      rightName: rightName,
    );
  }

  bool get canSpeak => state.phase == BattlePhase.idle;

  // ---------------------------------------------------------------- 発言と判定

  /// テキストの発言を判定してダメージを反映する。
  Future<void> submit(Side speaker, String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty) return;
    if (state.phase != BattlePhase.idle && !(state.phase == BattlePhase.recording && state.activeSide == speaker)) {
      return;
    }

    final session = _session;
    final request = buildRequest(speaker, text);
    state = state.copyWith(phase: BattlePhase.judging, activeSide: speaker, liveText: text);

    JudgeResult result;
    try {
      result = await ref.read(judgeServiceProvider).judge(request);
    } catch (_) {
      // どんな失敗でもデモを止めない
      result = ref.read(offlineJudgeServiceProvider).judgeNow(request);
    }
    if (session != _session) return; // バトルがやり直された
    applyJudgement(speaker, text, result);
  }

  JudgeRequest buildRequest(Side speaker, String text) {
    final log = state.log;
    final recent = log.length > historyLength ? log.sublist(log.length - historyLength) : log;
    return JudgeRequest(
      topic: state.topic,
      speakerName: state.player(speaker).name,
      opponentName: state.player(speaker.opponent).name,
      text: text,
      history: [
        for (final u in recent)
          HistoryEntry(
            speakerName: state.player(u.speaker).name,
            text: u.text,
            move: u.result.move,
          ),
      ],
      speakerPreviousTexts: [
        for (final u in log)
          if (u.speaker == speaker) u.text,
      ],
    );
  }

  /// 判定済みの発言を反映する。
  void applyJudgement(Side speaker, String text, JudgeResult result) {
    if (state.phase == BattlePhase.ko) return;
    state = DamageCalculator.apply(
      state,
      speaker: speaker,
      text: text,
      result: result,
    );
  }

  /// 制限時間切れ。HP が多い方の勝ち（同じなら引き分け）。
  void timeUp() {
    if (state.isOver) return;
    state = state.copyWith(timeUp: true, phase: BattlePhase.ko, clearActiveSide: true, liveText: '');
  }

  /// 直前の発言の話者を入れ替える（自動判別が間違えたとき用）。
  /// ログを最初から再計算するので、HP・コンボもすべて正しく直る。
  void swapLastSpeaker() {
    if (state.phase != BattlePhase.idle || state.log.isEmpty) return;
    final leftName = state.player(Side.left).name;
    final rightName = state.player(Side.right).name;
    String swapNames(String s) => s
        .replaceAll(leftName, '\u0000')
        .replaceAll(rightName, leftName)
        .replaceAll('\u0000', rightName);

    var s = BattleState.initial(topic: state.topic, leftName: leftName, rightName: rightName);
    for (var i = 0; i < state.log.length; i++) {
      final u = state.log[i];
      final isLast = i == state.log.length - 1;
      final r = u.result;
      s = DamageCalculator.apply(
        s,
        speaker: isLast ? u.speaker.opponent : u.speaker,
        text: u.text,
        result: isLast
            ? JudgeResult(
                move: r.move,
                damage: r.damage,
                commentary: leftName == rightName ? r.commentary : swapNames(r.commentary),
                reason: r.reason,
                source: r.source,
              )
            : r,
      );
    }
    state = s;
  }

  // ---------------------------------------------------------------- 録音

  /// ボタンを押したとき。録音を始められたら true。
  Future<bool> startRecording(Side side) async {
    if (!canSpeak) return false;
    state = state.copyWith(phase: BattlePhase.recording, activeSide: side, liveText: '');
    // 読み上げの声をマイクが拾わないように止める
    ref.read(effectsProvider).stopSpeaking();
    final session = _session;
    final ok = await ref.read(speechServiceProvider).start(
      onText: (t) {
        if (session == _session && state.phase == BattlePhase.recording && state.activeSide == side) {
          state = state.copyWith(liveText: t);
        }
      },
    );
    if (!ok && session == _session) {
      state = state.copyWith(phase: BattlePhase.idle, clearActiveSide: true, liveText: '');
    }
    return ok;
  }

  /// ボタンを離したとき。
  Future<RecordingOutcome> stopRecording(Side side) async {
    if (state.phase != BattlePhase.recording || state.activeSide != side) {
      return RecordingOutcome.ignored;
    }
    final speech = ref.read(speechServiceProvider);
    final session = _session;
    final text = await speech.stop();
    if (session != _session) return RecordingOutcome.ignored;
    if (text.isEmpty) {
      state = state.copyWith(phase: BattlePhase.idle, clearActiveSide: true, liveText: '');
      return speech.isAvailable ? RecordingOutcome.empty : RecordingOutcome.unavailable;
    }
    await submit(side, text);
    return RecordingOutcome.submitted;
  }

  /// 録音を取り消す（画面を離れるときなど）。
  Future<void> cancelRecording() async {
    if (state.phase != BattlePhase.recording) return;
    await ref.read(speechServiceProvider).cancel();
    state = state.copyWith(phase: BattlePhase.idle, clearActiveSide: true, liveText: '');
  }

  // ---------------------------------------------------------------- デバッグ

  /// 技を直接出す（デモ用の保険・動作確認用）。
  void debugHit(Side speaker, MoveType move) {
    if (!canSpeak) return;
    const damages = {
      MoveType.jab: 8,
      MoveType.strongPunch: 18,
      MoveType.counter: 24,
      MoveType.combo: 12,
      MoveType.selfDamage: 10,
    };
    applyJudgement(
      speaker,
      '（テスト）${move.label}',
      JudgeResult(
        move: move,
        damage: damages[move]!,
        commentary: '${move.label}が決まったァ！',
        reason: 'デバッグボタン',
        source: JudgeSource.debug,
      ),
    );
  }
}
