import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../logic/speaker_classifier.dart';
import '../models/side.dart';
import '../services/fallback_judge_service.dart';
import '../services/listening/continuous_listener.dart';
import '../services/voice/voice_meter.dart';
import '../services/judge_service.dart';
import '../services/llm_judge_service.dart';
import '../services/offline_judge_service.dart';
import '../services/photo/face_locator.dart';
import '../services/sfx_service.dart';
import '../services/speech_service.dart';
import '../services/tts_service.dart';

final appConfigProvider = Provider<AppConfig>((_) => AppConfig.fromEnvironment());

/// 発言の入力方式。
enum InputMode {
  /// マイクを聞き続け、話者を自動で決める（Web は声の高さ、Android は交互ターン）。
  auto('自動で聞き取る'),

  /// 自分側のボタンを押している間だけ録音する。
  pushToTalk('押して話す');

  const InputMode(this.label);
  final String label;
}

/// アプリ内で切り替えられる設定。
class AppSettings {
  const AppSettings({
    required this.offlineMode,
    this.showDebugButtons = false,
    this.ttsEnabled = true,
    this.sfxEnabled = true,
    this.inputMode = InputMode.auto,
    this.roundSeconds = 180,
    this.aiFaceCrop = true,
  });

  /// true なら LLM を使わずオフライン判定だけで動く。
  final bool offlineMode;

  final InputMode inputMode;

  /// ラウンドの制限時間（秒）。0 なら無制限。
  final int roundSeconds;

  /// バトル画面に技を直接出すボタンを表示する（デモ用の保険）。
  final bool showDebugButtons;

  /// 実況を読み上げる。
  final bool ttsEnabled;

  /// 効果音を鳴らす。
  final bool sfxEnabled;

  /// 顔写真を AI（Gemini）に送って顔の位置を探し、顔を中心に切り抜く。
  final bool aiFaceCrop;

  AppSettings copyWith({
    bool? offlineMode,
    bool? showDebugButtons,
    bool? ttsEnabled,
    bool? sfxEnabled,
    InputMode? inputMode,
    int? roundSeconds,
    bool? aiFaceCrop,
  }) =>
      AppSettings(
        offlineMode: offlineMode ?? this.offlineMode,
        showDebugButtons: showDebugButtons ?? this.showDebugButtons,
        ttsEnabled: ttsEnabled ?? this.ttsEnabled,
        sfxEnabled: sfxEnabled ?? this.sfxEnabled,
        inputMode: inputMode ?? this.inputMode,
        roundSeconds: roundSeconds ?? this.roundSeconds,
        aiFaceCrop: aiFaceCrop ?? this.aiFaceCrop,
      );
}

class AppSettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() =>
      // API キーがなければ最初からオフライン
      AppSettings(offlineMode: !ref.read(appConfigProvider).hasApiKey);

  void setOfflineMode(bool v) => state = state.copyWith(offlineMode: v);
  void setShowDebugButtons(bool v) => state = state.copyWith(showDebugButtons: v);
  void setTtsEnabled(bool v) => state = state.copyWith(ttsEnabled: v);
  void setSfxEnabled(bool v) => state = state.copyWith(sfxEnabled: v);
  void setInputMode(InputMode v) => state = state.copyWith(inputMode: v);
  void setRoundSeconds(int v) => state = state.copyWith(roundSeconds: v);
  void setAiFaceCrop(bool v) => state = state.copyWith(aiFaceCrop: v);
}

final appSettingsProvider = NotifierProvider<AppSettingsNotifier, AppSettings>(AppSettingsNotifier.new);

/// LLM 判定に失敗してオフラインに切り替えたときの通知（画面に出す）。
class JudgeNotice {
  JudgeNotice(this.message) : at = DateTime.now();
  final String message;
  final DateTime at;
}

final judgeNoticeProvider = StateProvider<JudgeNotice?>((_) => null);

final offlineJudgeServiceProvider = Provider((_) => OfflineJudgeService());

final judgeServiceProvider = Provider<JudgeService>((ref) {
  final config = ref.watch(appConfigProvider);
  final offline = ref.watch(offlineJudgeServiceProvider);
  final settings = ref.watch(appSettingsProvider.select((s) => s.offlineMode));
  if (settings || !config.hasApiKey) return offline;
  return FallbackJudgeService(
    primary: createLlmJudgeService(config),
    fallback: offline,
    timeout: config.timeout,
    onFallback: (e) {
      final why = JudgeException.describe(e, timeout: config.timeout);
      ref.read(judgeNoticeProvider.notifier).state = JudgeNotice('AI判定に失敗 → 簡易判定にしました\n$why');
      // ignore: avoid_print
      print('LLM judge failed (model=${config.model}): $why\n  raw: $e');
    },
  );
});

/// 今の判定モード。バトル画面に常に出して、キー未設定などにすぐ気づけるようにする。
final judgeModeLabelProvider = Provider<String>((ref) {
  final config = ref.watch(appConfigProvider);
  final offline = ref.watch(appSettingsProvider.select((s) => s.offlineMode));
  if (!config.hasApiKey) return '簡易判定（${config.apiKeyName} 未設定）';
  if (offline) return '簡易判定（オフラインモード）';
  return 'AI判定（${config.model}）';
});

final speechServiceProvider = Provider((_) => SpeechService());

final ttsServiceProvider = Provider((_) => TtsService());

final sfxServiceProvider = Provider((ref) {
  final s = SfxService();
  ref.onDispose(s.dispose);
  return s;
});

/// 設定を見て鳴らす・読むかを決める窓口。
class Effects {
  Effects(this._ref);
  final Ref _ref;

  void sfx(Sfx s) {
    if (_ref.read(appSettingsProvider).sfxEnabled) _ref.read(sfxServiceProvider).play(s);
  }

  Future<void> say(String text) async {
    if (_ref.read(appSettingsProvider).ttsEnabled) await _ref.read(ttsServiceProvider).speak(text);
  }

  Future<void> stopSpeaking() => _ref.read(ttsServiceProvider).stop();
}

final effectsProvider = Provider(Effects.new);

final continuousListenerProvider = Provider<ContinuousListener>((ref) {
  final l = createContinuousListener();
  ref.onDispose(l.stop);
  return l;
});

final voiceMeterProvider = Provider<VoiceMeter>((ref) {
  final m = createVoiceMeter();
  ref.onDispose(m.stop);
  return m;
});

/// 登録した各プレイヤーの声の特徴（高さとばらつき）。未登録は含まない。
final voiceProfilesProvider = StateProvider<Map<Side, VoiceProfile>>((_) => const {});

/// 各プレイヤーの顔写真（JPEG などのバイト列）。未設定は含まない。「もう一度」でも引き継ぐ。
final playerPhotosProvider = StateProvider<Map<Side, Uint8List>>((_) => const {});

/// 顔の位置探しに使える AI があるか（いまは画像を読める Gemini のみ）。
bool faceLocatorAvailable(AppConfig config) => config.hasApiKey && config.provider == LlmProvider.gemini;

/// AI で写真の顔の位置を探すサービス。Gemini のキーがあり、オフラインでなく、設定で ON のときだけ。
final faceLocatorProvider = Provider<FaceLocator?>((ref) {
  final config = ref.watch(appConfigProvider);
  final s = ref.watch(appSettingsProvider);
  if (!faceLocatorAvailable(config) || s.offlineMode || !s.aiFaceCrop) return null;
  return GeminiFaceLocator(config);
});
