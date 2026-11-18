import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_theme.dart';
import '../models/side.dart';
import '../providers/battle_controller.dart';
import '../providers/service_providers.dart';
import 'battle_screen.dart';
import 'voice_enroll_screen.dart';

const presetTopics = [
  '大学の授業はすべてオンラインにすべきか',
  'AIにレポートを手伝わせるのはアリか',
  '朝型と夜型、研究に向いているのはどっち',
  'ゼミ合宿は必要か',
  'SNSは人を幸せにしたか',
];

class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  late final TextEditingController _left;
  late final TextEditingController _right;
  late final TextEditingController _topic;

  @override
  void initState() {
    super.initState();
    // 「もう一度」で戻ってきたときは前回の値を引き継ぐ
    final prev = ref.read(battleControllerProvider);
    String keep(String v, String placeholder) => v == placeholder ? '' : v;
    _left = TextEditingController(text: keep(prev.player(Side.left).name, 'PLAYER 1'));
    _right = TextEditingController(text: keep(prev.player(Side.right).name, 'PLAYER 2'));
    _topic = TextEditingController(text: prev.topic);
  }

  @override
  void dispose() {
    _left.dispose();
    _right.dispose();
    _topic.dispose();
    super.dispose();
  }

  void _start() {
    final topic = _topic.text.trim().isEmpty ? presetTopics.first : _topic.text.trim();
    ref.read(battleControllerProvider.notifier).start(
          topic: topic,
          leftName: _left.text.trim().isEmpty ? 'PLAYER 1' : _left.text.trim(),
          rightName: _right.text.trim().isEmpty ? 'PLAYER 2' : _right.text.trim(),
        );
    // 自動で聞き取るモードで、声の高さを測れる環境（Web）なら声の登録へ
    final settings = ref.read(appSettingsProvider);
    final canVoiceId = settings.inputMode == InputMode.auto && ref.read(voiceMeterProvider).supported;
    if (!canVoiceId) ref.read(voiceProfilesProvider.notifier).state = const {};
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => canVoiceId ? const VoiceEnrollScreen() : const BattleScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget nameField(TextEditingController c, String label, Color color) => Expanded(
          child: TextField(
            controller: c,
            maxLength: 12,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: label,
              labelStyle: TextStyle(color: color),
              prefixIcon: Icon(Icons.person, color: color),
              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: color)),
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('バトル設定')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Row(
                  children: [
                    nameField(_left, '左のプレイヤー', AppColors.left),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text('VS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                    ),
                    nameField(_right, '右のプレイヤー', AppColors.right),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _topic,
                  maxLength: 60,
                  decoration: const InputDecoration(
                    labelText: 'お題',
                    hintText: '空欄なら1つ目のプリセット',
                    prefixIcon: Icon(Icons.forum),
                  ),
                ),
                const SizedBox(height: 8),
                const Text('プリセット', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in presetTopics)
                      ActionChip(
                        label: Text(t),
                        onPressed: () => setState(() => _topic.text = t),
                      ),
                  ],
                ),
                const SizedBox(height: 32),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic),
                  ),
                  onPressed: _start,
                  child: const Text('FIGHT!'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
