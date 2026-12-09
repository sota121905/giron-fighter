import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic/speaker_classifier.dart';
import '../models/battle_state.dart';
import '../models/side.dart';
import '../services/listening/continuous_listener.dart';
import 'battle_controller.dart';
import 'service_providers.dart';

/// 話者をどう決めているか。
enum SpeakerMode {
  /// 声の高さで判別（Web で2人とも登録済み）。
  voice('声で判別'),

  /// 交互に話す前提で決める。
  turns('交互ターン');

  const SpeakerMode(this.label);
  final String label;
}

class ListeningState {
  const ListeningState({
    this.running = false,
    this.partial = '',
    this.muted = false,
    this.mode = SpeakerMode.turns,
    this.error,
    this.armed = false,
  });

  final bool running;

  /// FIGHT! のあとか。それまでは起動済みでも聞いたものを捨てる（開始演出中の準備運転）。
  final bool armed;

  /// 聞き取り中の途中経過。
  final String partial;

  /// 読み上げ中で聞き取りを止めている。
  final bool muted;
  final SpeakerMode mode;
  final String? error;

  ListeningState copyWith({
    bool? running,
    String? partial,
    bool? muted,
    SpeakerMode? mode,
    String? error,
    bool clearError = false,
    bool? armed,
  }) =>
      ListeningState(
        running: running ?? this.running,
        partial: partial ?? this.partial,
        muted: muted ?? this.muted,
        mode: mode ?? this.mode,
        error: clearError ? null : (error ?? this.error),
        armed: armed ?? this.armed,
      );
}

final listeningControllerProvider = NotifierProvider<ListeningController, ListeningState>(ListeningController.new);

/// 「自動で聞き取る」モードの司令塔。
/// 聞き取った発言の話者を決め、順番に判定へ回す。
class ListeningController extends Notifier<ListeningState> {
  final _queue = <({Side side, String text})>[];
  bool _processing = false;

  /// 直前に声のプロフィールを寄せたときの、寄せる前の状態（「逆！」で戻すため）。
  ({String text, Map<Side, VoiceProfile> before})? _lastAdapt;

  /// 「逆！」で話者を直したとき、その発言で寄せたプロフィールを元に戻す。
  void undoAdaptFor(String text) {
    final a = _lastAdapt;
    if (a == null || a.text != text) return;
    ref.read(voiceProfilesProvider.notifier).state = a.before;
    _lastAdapt = null;
  }
  VoidCallback? _ttsListener;

  @override
  ListeningState build() {
    ref.onDispose(() => _detachTts());
    return const ListeningState();
  }

  ContinuousListener get _listener => ref.read(continuousListenerProvider);

  /// 聞き取りを起動する。[armed] が false なら起動だけして、[arm] まで聞いたものを捨てる。
  /// 音声認識の起動には時間がかかるので、バトル画面を開いた時点で準備しておく。
  Future<void> start({bool armed = true}) async {
    if (state.running) {
      if (armed) arm();
      return;
    }
    state = state.copyWith(armed: armed);
    final profiles = ref.read(voiceProfilesProvider);
    final meter = ref.read(voiceMeterProvider);
    var mode = SpeakerMode.turns;
    if (meter.supported &&
        profiles.length == 2 &&
        SpeakerClassifier.profilesDistinguishable(profiles[Side.left]!, profiles[Side.right]!)) {
      if (await meter.start()) mode = SpeakerMode.voice;
    }

    _attachTts();
    final ok = await _listener.start(
      onPartial: (t) {
        if (state.armed) state = state.copyWith(partial: t);
      },
      onUtterance: _onUtterance,
      onError: (m) => state = state.copyWith(error: m, running: false),
    );
    state = state.copyWith(
      running: ok,
      mode: mode,
      error: ok ? null : 'この端末・ブラウザでは音声認識が使えません。テキストで発言してください。',
      clearError: ok,
    );
  }

  /// FIGHT! で聞き取りを有効にする。
  void arm() {
    if (state.armed) return;
    state = state.copyWith(armed: true);
    _updateMute();
  }

  Future<void> stop() async {
    _queue.clear();
    _detachTts();
    await _listener.stop();
    ref.read(voiceMeterProvider).stop();
    state = state.copyWith(running: false, partial: '', muted: false, armed: false);
  }

  // 実況の読み上げ中・開始前は聞いたものを捨てる
  void _updateMute() {
    final speaking = ref.read(ttsServiceProvider).speaking.value;
    _listener.muted = speaking || !state.armed;
    state = state.copyWith(muted: speaking, partial: (speaking || !state.armed) ? '' : null);
  }

  void _attachTts() {
    _detachTts();
    final speaking = ref.read(ttsServiceProvider).speaking;
    speaking.addListener(_updateMute);
    _ttsListener = () => speaking.removeListener(_updateMute);
    _updateMute();
  }

  void _detachTts() {
    _ttsListener?.call();
    _ttsListener = null;
  }

  void _onUtterance(HeardUtterance u) {
    state = state.copyWith(partial: '');
    if (!state.armed) return;
    final battle = ref.read(battleControllerProvider);
    if (battle.isOver) return;
    final side = decideSpeaker(u);
    _queue.add((side: side, text: u.text));
    _drain();
  }

  /// 話者を決める。声で判別できなければ交互ターン。
  Side decideSpeaker(HeardUtterance u) {
    if (state.mode == SpeakerMode.voice) {
      final profiles = ref.read(voiceProfilesProvider);
      final pitches = ref.read(voiceMeterProvider).pitchesBetween(
            u.start.subtract(const Duration(milliseconds: 300)),
            u.end,
          );
      final d = SpeakerClassifier.classifyFrames(
        pitchesHz: pitches,
        left: profiles[Side.left],
        right: profiles[Side.right],
      );
      debugPrint('voice id: frames=${d.frames} conf=${d.confidence.toStringAsFixed(2)} -> ${d.side}');
      final side = d.side;
      if (side != null) {
        // 確かな判別なら、その人の登録した声を少しだけ今の声に寄せる（声の調子の変化に追従）
        final median = d.medianLog2;
        final p = profiles[side];
        if (d.isSure && median != null && p != null) {
          _lastAdapt = (text: u.text, before: profiles);
          ref.read(voiceProfilesProvider.notifier).state = {...profiles, side: p.adaptTo(median)};
        }
        return side;
      }
    }
    return nextTurn;
  }

  /// 交互ターンなら次に話すはずの人。
  Side get nextTurn {
    final battle = ref.read(battleControllerProvider);
    final last = _queue.isNotEmpty ? _queue.last.side : battle.lastHit?.speaker;
    return last?.opponent ?? Side.left;
  }

  Future<void> _drain() async {
    if (_processing) return;
    _processing = true;
    try {
      while (_queue.isNotEmpty) {
        // 判定中・テキスト入力中なら空くまで待つ
        var waited = 0;
        while (ref.read(battleControllerProvider).phase != BattlePhase.idle && waited < 300) {
          if (ref.read(battleControllerProvider).isOver) {
            _queue.clear();
            return;
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
          waited++;
        }
        final next = _queue.removeAt(0);
        await ref.read(battleControllerProvider.notifier).submit(next.side, next.text);
      }
    } finally {
      _processing = false;
    }
  }
}
