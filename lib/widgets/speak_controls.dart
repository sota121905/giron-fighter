import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_theme.dart';
import '../models/battle_state.dart';
import '../models/move_type.dart';
import '../models/side.dart';
import '../providers/battle_controller.dart';
import '../providers/service_providers.dart';
import 'text_input_sheet.dart';

/// 各プレイヤーの操作部：押して話すボタン、テキスト入力、（任意で）デバッグボタン。
class SpeakControls extends ConsumerWidget {
  const SpeakControls({super.key, required this.side, this.mode = InputMode.pushToTalk});

  final Side side;
  final InputMode mode;

  Future<void> _openTextInput(
    BuildContext context,
    WidgetRef ref, {
    String initialText = '',
    String? message,
  }) async {
    final state = ref.read(battleControllerProvider);
    final text = await showTextInputSheet(
      context,
      side: side,
      playerName: state.player(side).name,
      initialText: initialText,
      message: message,
    );
    if (text != null) {
      await ref.read(battleControllerProvider.notifier).submit(side, text);
    }
  }

  Future<void> _onPress(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(battleControllerProvider.notifier);
    if (!controller.canSpeak) return;
    final ok = await controller.startRecording(side);
    if (!ok && context.mounted && controller.canSpeak) {
      await _openTextInput(context, ref, message: 'この端末・ブラウザでは音声認識が使えません（マイクの許可も確認してください）。テキストで入力してください。');
    }
  }

  Future<void> _onRelease(BuildContext context, WidgetRef ref) async {
    final outcome = await ref.read(battleControllerProvider.notifier).stopRecording(side);
    if (!context.mounted) return;
    switch (outcome) {
      case RecordingOutcome.empty:
        await _openTextInput(context, ref, message: '聞き取れませんでした。テキストで入力してください。');
      case RecordingOutcome.unavailable:
        await _openTextInput(context, ref, message: 'この端末・ブラウザでは音声認識が使えません。テキストで入力してください。');
      case RecordingOutcome.submitted:
      case RecordingOutcome.ignored:
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(battleControllerProvider);
    final showDebug = ref.watch(appSettingsProvider.select((s) => s.showDebugButtons));
    final color = AppColors.of(side);
    final isMine = state.activeSide == side;
    final recording = isMine && state.phase == BattlePhase.recording;
    final judging = isMine && state.phase == BattlePhase.judging;
    final idle = state.phase == BattlePhase.idle;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SpeechBubble(
          visible: recording || judging,
          color: color,
          text: state.liveText,
          judging: judging,
        ),
        const SizedBox(height: 8),
        // 押している間だけ録音する（「押して話す」モードのときだけ）
        if (mode == InputMode.pushToTalk)
          Listener(
            onPointerDown: idle ? (_) => _onPress(context, ref) : null,
            // 状態の判定は stopRecording 側でするので常に渡す
            onPointerUp: (_) => _onRelease(context, ref),
            onPointerCancel: (_) => _onRelease(context, ref),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 76,
              width: double.infinity,
              decoration: BoxDecoration(
                color: recording ? color : color.withOpacity(idle ? 0.25 : 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: idle || recording ? color : Colors.white12, width: 3),
                boxShadow:
                    recording ? [BoxShadow(color: color.withOpacity(0.7), blurRadius: 24, spreadRadius: 2)] : null,
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(recording ? Icons.graphic_eq : Icons.mic,
                      size: 30, color: idle || recording ? Colors.white : Colors.white24),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      recording ? '話し中…離すと攻撃' : '押して話す',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: idle || recording ? Colors.white : Colors.white24,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: idle ? () => _openTextInput(context, ref) : null,
          icon: const Icon(Icons.keyboard, size: 18),
          label: const Text('テキストで発言'),
          style: TextButton.styleFrom(
            foregroundColor: Colors.white,
            backgroundColor: Colors.black.withOpacity(0.45),
            side: BorderSide(color: color),
          ),
        ),
        if (showDebug)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final move in MoveType.values)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: move.color,
                    side: BorderSide(color: move.color),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: idle ? () => ref.read(battleControllerProvider.notifier).debugHit(side, move) : null,
                  child: Text(move.label, style: const TextStyle(fontSize: 12)),
                ),
            ],
          ),
      ],
    );
  }
}

class _SpeechBubble extends StatelessWidget {
  const _SpeechBubble({
    required this.visible,
    required this.color,
    required this.text,
    required this.judging,
  });

  final bool visible;
  final Color color;
  final String text;
  final bool judging;

  @override
  Widget build(BuildContext context) {
    // 表示しないときは場所も取らない（狭い画面でファイターを大きく見せるため）
    if (!visible) return const SizedBox.shrink();
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: 1,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.6),
          border: Border.all(color: color),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            if (judging)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            Expanded(
              child: Text(
                text.isEmpty ? (judging ? '判定中…' : '聞き取り中…') : '「$text」',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
