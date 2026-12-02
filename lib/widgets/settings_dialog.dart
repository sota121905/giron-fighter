import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/service_providers.dart';
import '../services/judge_service.dart';
import '../services/llm_judge_service.dart';

Future<void> showSettingsDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _SettingsDialog());

class _SettingsDialog extends ConsumerWidget {
  const _SettingsDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider);
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);

    return AlertDialog(
      title: const Text('設定'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('発言の入力'),
          const SizedBox(height: 6),
          SegmentedButton<InputMode>(
            segments: [
              for (final m in InputMode.values) ButtonSegment(value: m, label: Text(m.label)),
            ],
            selected: {settings.inputMode},
            onSelectionChanged: (s) => notifier.setInputMode(s.first),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(
              settings.inputMode == InputMode.auto
                  ? 'マイクを聞き続けます。Web は登録した声の高さで話者を判別、Android は交互ターン制です。'
                  : '自分側のボタンを押している間だけ録音します。',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ),
          const Text('制限時間'),
          const SizedBox(height: 6),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 120, label: Text('2分')),
              ButtonSegment(value: 180, label: Text('3分')),
              ButtonSegment(value: 300, label: Text('5分')),
              ButtonSegment(value: 0, label: Text('なし')),
            ],
            selected: {settings.roundSeconds},
            onSelectionChanged: (s) => notifier.setRoundSeconds(s.first),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('オフラインモード'),
            subtitle: Text(
              config.hasApiKey
                  ? 'LLMを使わず、キーワードと長さで判定します'
                  : 'APIキーが未設定のため常にオフラインです\n（--dart-define=ANTHROPIC_API_KEY=...）',
            ),
            value: settings.offlineMode || !config.hasApiKey,
            onChanged: config.hasApiKey ? notifier.setOfflineMode : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('実況の読み上げ'),
            value: settings.ttsEnabled,
            onChanged: notifier.setTtsEnabled,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('効果音'),
            value: settings.sfxEnabled,
            onChanged: notifier.setSfxEnabled,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('デバッグボタン'),
            subtitle: const Text('バトル画面に技を直接出すボタンを表示'),
            value: settings.showDebugButtons,
            onChanged: notifier.setShowDebugButtons,
          ),
          const Divider(),
          Text('モデル: ${config.model}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
          Text('effort: ${config.effort} / タイムアウト: ${config.timeout.inSeconds}秒',
              style: const TextStyle(fontSize: 12, color: Colors.white70)),
          if (config.hasApiKey) const _ConnectionTest(),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('閉じる')),
      ],
    );
  }
}

/// 本番と同じ呼び出しで Claude に1回判定させ、結果と所要時間を表示する（デモ前の確認用）。
class _ConnectionTest extends ConsumerStatefulWidget {
  const _ConnectionTest();

  @override
  ConsumerState<_ConnectionTest> createState() => _ConnectionTestState();
}

class _ConnectionTestState extends ConsumerState<_ConnectionTest> {
  bool _running = false;
  String? _result;
  bool _ok = false;

  Future<void> _run() async {
    setState(() {
      _running = true;
      _result = null;
    });
    final config = ref.read(appConfigProvider);
    final sw = Stopwatch()..start();
    try {
      final r = await LlmJudgeService(config)
          .judge(const JudgeRequest(
            topic: 'ゼミ合宿は必要か',
            speakerName: 'テスト',
            opponentName: 'あいて',
            text: 'それって本当に合宿じゃないとできないことですか？オンラインでも代わりになりませんか？',
          ))
          .timeout(config.timeout);
      _ok = true;
      _result = 'OK（${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)}秒）\n'
          '${r.move.label} ${r.damage}ダメージ「${r.commentary}」';
    } catch (e) {
      _ok = false;
      _result = e is TimeoutException ? '${config.timeout.inSeconds}秒以内に返ってきませんでした（本番ではオフライン判定になります）' : '失敗：$e';
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OutlinedButton.icon(
            onPressed: _running ? null : _run,
            icon: _running
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.wifi_tethering),
            label: const Text('LLM 接続テスト'),
          ),
          if (_result != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _result!,
                style: TextStyle(fontSize: 12, color: _ok ? Colors.greenAccent : Colors.amberAccent),
              ),
            ),
        ],
      ),
    );
  }
}

/// 現在の判定モードを短く表す。
String judgeModeLabel(WidgetRef ref) {
  final config = ref.watch(appConfigProvider);
  final settings = ref.watch(appSettingsProvider);
  if (settings.offlineMode || !config.hasApiKey) return '判定：オフライン';
  return '判定：Claude（${config.model}）';
}
