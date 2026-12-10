import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_theme.dart';
import '../models/battle_state.dart';
import '../models/judge_result.dart';
import '../models/side.dart';
import '../providers/battle_controller.dart';
import '../providers/listening_controller.dart';
import '../providers/service_providers.dart';
import '../services/sfx_service.dart';
import '../widgets/battle_hud.dart';
import '../widgets/battle_overlays.dart';
import '../widgets/commentary_banner.dart';
import '../widgets/fighter_panel.dart';
import '../widgets/listening_bar.dart';
import '../widgets/move_telop.dart';
import '../widgets/shake_wrapper.dart';
import '../widgets/speak_controls.dart';
import '../widgets/stage_background.dart';
import 'result_screen.dart';

class BattleScreen extends ConsumerStatefulWidget {
  const BattleScreen({super.key});

  @override
  ConsumerState<BattleScreen> createState() => _BattleScreenState();
}

class _BattleScreenState extends ConsumerState<BattleScreen> {
  bool _navigating = false;
  late final BattleController _controller;
  late final ListeningController _listening;
  late final InputMode _inputMode;
  late final ProviderContainer _container;
  NavigatorState? _navigator;
  Timer? _clock;
  int? _secondsLeft;

  /// 画面遷移の途中など、ツリーから外れている（deactivate された）間は false。
  /// Web ではタブが裏にあるとフレームが進まず、外れたままタイマーだけ動き続けることがある。
  bool _active = true;

  @override
  void initState() {
    super.initState();
    // タイマーや非同期処理から読むときは context を通さない（外れた後に ref.read すると例外になる）
    _container = ProviderScope.containerOf(context, listen: false);
    _controller = ref.read(battleControllerProvider.notifier);
    _listening = ref.read(listeningControllerProvider.notifier);
    final settings = ref.read(appSettingsProvider);
    _inputMode = settings.inputMode;
    _secondsLeft = settings.roundSeconds > 0 ? settings.roundSeconds : null;
    // 音声認識の起動には時間がかかるので、開始演出の裏で起動だけしておく（FIGHT! で有効化）
    if (_inputMode == InputMode.auto) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _listening.start(armed: false);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _navigator = Navigator.maybeOf(context);
  }

  @override
  void deactivate() {
    _active = false;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _active = true;
  }

  @override
  void dispose() {
    _clock?.cancel();
    // 画面を離れたらマイクを止める
    _controller.cancelRecording();
    _listening.stop();
    super.dispose();
  }

  void _onFight() {
    // 掛け声は読み上げない（読み上げ中はマイクを止めるので、すぐ話し始められるように効果音だけ）
    ref.read(effectsProvider).sfx(Sfx.fight);
    if (_inputMode == InputMode.auto) _listening.start(armed: true);
    if (_secondsLeft != null) {
      _clock = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_active || _navigating || _container.read(battleControllerProvider).isOver) return;
        setState(() => _secondsLeft = (_secondsLeft ?? 1) - 1);
        if (_secondsLeft! <= 0) {
          _clock?.cancel();
          _controller.timeUp();
        }
      });
    }
  }

  /// 技が決まったとき：効果音と実況の読み上げ。
  void _onHit() {
    final state = _container.read(battleControllerProvider);
    final hit = state.lastHit;
    if (hit == null) return;
    final effects = _container.read(effectsProvider);
    effects.sfx(Sfx.forMove(hit.result.move));
    // 決着の一撃は _onKo でまとめて読む
    if (!state.isOver) effects.say(hit.result.commentary);
  }

  Future<void> _onKo() async {
    if (_navigating) return;
    _navigating = true;
    _clock?.cancel();
    _listening.stop();
    final state = _container.read(battleControllerProvider);
    final effects = _container.read(effectsProvider);
    final navigator = _navigator;
    final winner = state.winner;
    final winnerLine = winner == null ? '引き分け！' : '勝者、${state.player(winner).name}！';
    final line = state.timeUp ? 'タイムアップ！ $winnerLine' : '${state.lastHit?.result.commentary ?? ''} ケーオー！ $winnerLine';

    Future.delayed(const Duration(milliseconds: 250), () => effects.sfx(Sfx.ko));
    // 演出の最低時間と、読み上げが終わるのを両方待つ（読み上げは最大10秒で打ち切り）
    await Future.wait([
      Future<void>.delayed(const Duration(milliseconds: 3800)),
      effects.say(line).timeout(const Duration(seconds: 10), onTimeout: () {}),
    ]);
    if (!mounted || navigator == null) return;
    navigator.pushReplacement(MaterialPageRoute(builder: (_) => const ResultScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(battleControllerProvider);
    ref.listen(battleControllerProvider.select((s) => s.lastHit?.id), (prev, next) {
      if (next != null && next != prev) _onHit();
    });
    ref.listen(battleControllerProvider.select((s) => s.phase), (_, phase) {
      if (phase == BattlePhase.ko) _onKo();
    });
    ref.listen(judgeNoticeProvider, (_, notice) {
      if (notice == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(notice.message),
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
        ));
    });

    final last = state.lastHit;
    final shake = last == null ? 0.0 : (4 + last.appliedDamage * 0.6);
    final winner = state.winner;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          ShakeWrapper(
            trigger: last?.id,
            intensity: shake,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const StageBackground(),
                SafeArea(
                  child: Column(
                    children: [
                      BattleHud(state: state, secondsLeft: _secondsLeft),
                      _JudgeModeChip(label: _judgeStatus(ref.watch(judgeModeLabelProvider), state)),
                      Expanded(
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Row(
                              children: [
                                for (final side in Side.values)
                                  Expanded(
                                    child: FighterPanel(
                                      side: side,
                                      state: state,
                                      controls: SpeakControls(side: side, mode: _inputMode),
                                      photo: ref.watch(playerPhotosProvider)[side],
                                    ),
                                  ),
                              ],
                            ),
                            Positioned.fill(
                              child: Align(
                                alignment: const Alignment(0, -0.45),
                                child: MoveTelop(hit: last),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_inputMode == InputMode.auto) const ListeningBar(),
                      CommentaryBanner(
                        hit: last,
                        onSwap: state.phase == BattlePhase.idle
                            ? () {
                                final text = last?.text;
                                _controller.swapLastSpeaker();
                                if (text != null) ref.read(listeningControllerProvider.notifier).undoAdaptFor(text);
                              }
                            : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          RoundStartOverlay(
            leftName: state.player(Side.left).name,
            rightName: state.player(Side.right).name,
            onFight: _onFight,
          ),
          if (state.isOver)
            KoOverlay(
              title: state.timeUp ? 'TIME UP' : 'K.O.',
              winnerName: winner == null ? null : state.player(winner).name,
              winnerColor: winner == null ? Colors.white : AppColors.of(winner),
            ),
        ],
      ),
    );
  }
}

/// 設定上のモードに、直前の発言が実際にどちらで判定されたかを足す。
/// （「AI判定」の設定でも、API エラー時は簡易判定に切り替わっているため）
String _judgeStatus(String mode, BattleState state) {
  if (!mode.startsWith('AI判定')) return mode;
  final realJudged = state.log.where((u) => u.result.source != JudgeSource.debug);
  if (realJudged.isEmpty) return '$mode・未確認';
  return realJudged.last.result.source == JudgeSource.llm ? '$mode・OK' : 'AI判定に失敗中 → 簡易判定で代用';
}

/// 今の判定モード（AI判定／簡易判定）を HUD の下に小さく出す。
class _JudgeModeChip extends StatelessWidget {
  const _JudgeModeChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final ai = label.startsWith('AI');
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: ai ? const Color(0xFF64FFDA) : const Color(0xFFFFB74D),
          shadows: outlineShadows(),
        ),
      ),
    );
  }
}
