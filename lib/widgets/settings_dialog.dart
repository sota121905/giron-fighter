import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/service_providers.dart';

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
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('閉じる')),
      ],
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
