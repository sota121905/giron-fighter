import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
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
                  ? 'LLMを使わず、キーワードとお題との関連で判定します'
                  : 'APIキーが未設定のため常にオフラインです\n（dart_defines.json の GEMINI_API_KEY か ANTHROPIC_API_KEY）',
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
            title: const Text('顔写真を AI で切り抜く'),
            subtitle: Text(
              faceLocatorAvailable(config)
                  ? '写真を Gemini に送って顔の位置を探し、顔が真ん中に来るようにします（OFF なら写真は端末の外に出ません）'
                  : 'Gemini のキーがあるときだけ使えます（今は中央で切り抜きます）',
            ),
            value: settings.aiFaceCrop && faceLocatorAvailable(config) && !settings.offlineMode,
            onChanged: faceLocatorAvailable(config) && !settings.offlineMode ? notifier.setAiFaceCrop : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('デバッグボタン'),
            subtitle: const Text('バトル画面に技を直接出すボタンを表示'),
            value: settings.showDebugButtons,
            onChanged: notifier.setShowDebugButtons,
          ),
          const Divider(),
          Text('AI: ${config.provider.label}（${config.model}）',
              style: const TextStyle(fontSize: 12, color: Colors.white70)),
          Text(
              '${config.provider == LlmProvider.claude ? 'effort: ${config.effort} / ' : ''}'
              'タイムアウト: ${config.timeout.inSeconds}秒',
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

/// Claude に判定させて結果と所要時間を表示する（デモ前の確認用）。
/// リクエストの任意項目を1つずつ外した4つの構成を順に試し、どれが失敗の原因かを切り分ける。
class _ConnectionTest extends ConsumerStatefulWidget {
  const _ConnectionTest();

  @override
  ConsumerState<_ConnectionTest> createState() => _ConnectionTestState();
}

class _ConnectionTestState extends ConsumerState<_ConnectionTest> {
  bool _running = false;
  List<RequestVariant> _variants = RequestVariant.values;
  final _results = <RequestVariant, ({bool ok, String text})>{};

  static const _request = JudgeRequest(
    topic: 'ゼミ合宿は必要か',
    speakerName: 'テスト',
    opponentName: 'あいて',
    text: 'それって本当に合宿じゃないとできないことですか？オンラインでも代わりになりませんか？',
  );

  Future<void> _run() async {
    setState(() {
      _running = true;
      _results.clear();
    });
    final config = ref.read(appConfigProvider);
    final service = createLlmJudgeService(config);
    _variants = service.testVariants;
    for (final v in _variants) {
      final sw = Stopwatch()..start();
      ({bool ok, String text}) r;
      try {
        final res = await service.judgeWith(_request, variant: v, retryMinimal: false).timeout(config.timeout);
        final sec = (sw.elapsedMilliseconds / 1000).toStringAsFixed(1);
        r = (ok: true, text: 'OK $sec秒  ${res.move.label} ${res.damage}「${res.commentary}」');
      } catch (e) {
        r = (ok: false, text: '失敗：${JudgeException.describe(e, timeout: config.timeout)}');
      }
      // ignore: avoid_print
      print('connection test [${v.name}] ${r.text}');
      if (!mounted) return;
      setState(() => _results[v] = r);
    }
    if (mounted) setState(() => _running = false);
  }

  String? get _diagnosis {
    if (_results.length < _variants.length) return null;
    final full = _results[RequestVariant.full]!.ok;
    if (full) return '本番の構成（全部入り）で動いています。';
    if (_results.values.every((r) => !r.ok)) {
      return 'どの構成でも失敗。キー・ネットワーク・タイムアウトを確認してください。';
    }
    if (_results[RequestVariant.noFallbacks]?.ok ?? false) return 'fallbacks が原因のようです。';
    if (_results[RequestVariant.noStructured]?.ok ?? false) return '構造化出力が原因のようです。';
    return '任意項目のどれかが原因のようです（最小構成なら動きます）。';
  }

  @override
  Widget build(BuildContext context) {
    final diagnosis = _diagnosis;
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
          for (final e in _results.entries)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${e.key.label}：${e.value.text}',
                style: TextStyle(fontSize: 12, color: e.value.ok ? Colors.greenAccent : Colors.amberAccent),
              ),
            ),
          if (diagnosis != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(diagnosis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
    );
  }
}

/// 現在の判定モードを短く表す。
String judgeModeLabel(WidgetRef ref) => '判定：${ref.watch(judgeModeLabelProvider)}';
