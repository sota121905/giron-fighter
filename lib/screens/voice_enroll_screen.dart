import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_theme.dart';
import '../logic/speaker_classifier.dart';
import '../models/side.dart';
import '../providers/battle_controller.dart';
import '../providers/service_providers.dart';
import '../services/voice/voice_meter.dart';
import 'battle_screen.dart';

/// 話者を声で判別するために、2人の声の高さを登録する。
class VoiceEnrollScreen extends ConsumerStatefulWidget {
  const VoiceEnrollScreen({super.key});

  @override
  ConsumerState<VoiceEnrollScreen> createState() => _VoiceEnrollScreenState();
}

class _VoiceEnrollScreenState extends ConsumerState<VoiceEnrollScreen> {
  static const recordFor = Duration(seconds: 5);
  static const sampleLine = '「異議あり！その意見、データで説明してもらえますか？」';

  // 「もう一度」のときは前回の登録を引き継ぐ（録り直しもできる）
  late final _profiles = Map<Side, VoiceProfile>.of(ref.read(voiceProfilesProvider));
  Side? _recording;
  double _progress = 0;
  String? _message;
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _record(Side side) async {
    final meter = ref.read(voiceMeterProvider);
    if (!await meter.start()) {
      setState(() => _message = 'マイクを使えませんでした。ブラウザでマイクを許可してください。');
      return;
    }
    final start = DateTime.now();
    setState(() {
      _recording = side;
      _progress = 0;
      _message = null;
    });
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 80), (t) {
      final elapsed = DateTime.now().difference(start);
      if (elapsed >= recordFor) {
        t.cancel();
        final profile = VoiceProfile.fromPitches(meter.pitchesBetween(start, DateTime.now()));
        setState(() {
          _recording = null;
          if (profile == null) {
            _message = '声を十分に拾えませんでした。マイクに近づいて、もう少し大きな声でもう一度。';
          } else {
            _profiles[side] = profile;
          }
        });
      } else {
        setState(() => _progress = elapsed.inMilliseconds / recordFor.inMilliseconds);
      }
    });
  }

  void _go({required bool useVoice}) {
    ref.read(voiceProfilesProvider.notifier).state = useVoice ? Map.of(_profiles) : const {};
    if (!useVoice) ref.read(voiceMeterProvider).stop();
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const BattleScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final battle = ref.watch(battleControllerProvider);
    final meter = ref.watch(voiceMeterProvider);
    final both = _profiles.length == 2;
    final distinguishable =
        both && SpeakerClassifier.profilesDistinguishable(_profiles[Side.left]!, _profiles[Side.right]!);
    final separability = both ? SpeakerClassifier.separability(_profiles[Side.left]!, _profiles[Side.right]!) : null;
    final (sepLabel, sepColor) = switch (separability) {
      null => ('', Colors.white),
      >= 2.0 => ('判別しやすさ：◎ とても判別しやすい', Colors.greenAccent),
      >= 1.2 => ('判別しやすさ：○ 判別できそう', Colors.lightGreenAccent),
      _ when distinguishable => ('判別しやすさ：△ ときどき間違えそう（「逆！」ボタンで直せます）', Colors.amberAccent),
      _ => ('', Colors.white),
    };

    Widget card(Side side) {
      final color = AppColors.of(side);
      final hz = _profiles[side]?.hz;
      final isRec = _recording == side;
      return Expanded(
        child: Container(
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            border: Border.all(color: color, width: 2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Text(battle.player(side).name, style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              SizedBox(
                height: 56,
                child: isRec
                    ? Column(children: [
                        LinearProgressIndicator(value: _progress, color: color),
                        const SizedBox(height: 8),
                        _LevelBar(meter: meter, color: color),
                      ])
                    : Center(
                        child: Text(
                          hz == null ? '未登録' : '登録済み（${hz.round()} Hz）',
                          style: TextStyle(color: hz == null ? Colors.white54 : Colors.white),
                        ),
                      ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: color),
                onPressed: _recording == null ? () => _record(side) : null,
                icon: const Icon(Icons.mic),
                label: Text(hz == null ? '声を登録' : '録り直す'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('声の登録')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'ボタンを押してから5秒間、次のセリフを普段の議論と同じ声の大きさ・調子で読んでください。\n'
                  '声の高さで、どちらが話したかを自動で判別します。',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(sampleLine,
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(children: [card(Side.left), card(Side.right)]),
                if (_message != null)
                  Text(_message!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.amberAccent)),
                if (sepLabel.isNotEmpty)
                  Text(sepLabel, textAlign: TextAlign.center, style: TextStyle(color: sepColor)),
                if (both && !distinguishable)
                  const Text(
                    '2人の声の高さが近すぎて判別が難しそうです。交互ターン制で始めるのがおすすめです。',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.amberAccent),
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: distinguishable && _recording == null ? () => _go(useVoice: true) : null,
                  child: const Text('声で判別して FIGHT!', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _recording == null ? () => _go(useVoice: false) : null,
                  child: const Text('登録せずに始める（交互ターン制）'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 録音中の音量メーター。
class _LevelBar extends StatefulWidget {
  const _LevelBar({required this.meter, required this.color});
  final VoiceMeter meter;
  final Color color;

  @override
  State<_LevelBar> createState() => _LevelBarState();
}

class _LevelBarState extends State<_LevelBar> {
  late final Timer _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 80), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final level = widget.meter.level.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(value: level, minHeight: 10, color: widget.color, backgroundColor: Colors.white12),
    );
  }
}
