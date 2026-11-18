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
  });

  final bool running;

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
  }) =>
      ListeningState(
        running: running ?? this.running,
        partial: partial ?? this.partial,
        muted: muted ?? this.muted,
        mode: mode ?? this.mode,
        error: clearError ? null : (error ?? this.error),
      );
}

final listeningControllerProvider =
    NotifierProvider<ListeningController, ListeningState>(ListeningController.new);

/// 「自動で聞き取る」モードの司令塔。
/// 聞き取った発言の話者を決め、順番に判定へ回す。
class ListeningController extends Notifier<ListeningState> {
  final _queue = <({Side side, String text})>[];
  bool _processing = false;
  VoidCallback? _ttsListener;

  @override
  ListeningState build() {
    ref.onDispose(() => _detachTts());
    return const ListeningState();
  }

  ContinuousListener get _listener => ref.read(continuousListenerProvider);

  Future<void> start() async {
    if (state.running) return;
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
      onPartial: (t) => state = state.copyWith(partial: t),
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

  Future<void> stop() async {
    _queue.clear();
    _detachTts();
    await _listener.stop();
    ref.read(voiceMeterProvider).stop();
    state = state.copyWith(running: false, partial: '', muted: false);
  }

  // 実況の読み上げ中は聞いたものを捨てる
  void _attachTts() {
    _detachTts();
    final speaking = ref.read(ttsServiceProvider).speaking;
    void update() {
      _listener.muted = speaking.value;
      state = state.copyWith(muted: speaking.value, partial: speaking.value ? '' : null);
    }

    speaking.addListener(update);
    _ttsListener = () => speaking.removeListener(update);
    update();
  }

  void _detachTts() {
    _ttsListener?.call();
    _ttsListener = null;
  }

  void _onUtterance(HeardUtterance u) {
    state = state.copyWith(partial: '');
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
      final pitch = ref.read(voiceMeterProvider).medianPitch(
            u.start.subtract(const Duration(milliseconds: 300)),
            u.end,
          );
      final side = SpeakerClassifier.classify(
        pitch: pitch,
        leftProfile: profiles[Side.left],
        rightProfile: profiles[Side.right],
      );
      debugPrint('voice id: pitch=${pitch?.toStringAsFixed(1)} -> $side');
      if (side != null) return side;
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
