import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_theme.dart';
import '../widgets/photo_picker_button.dart';
import '../models/side.dart';
import '../providers/battle_controller.dart';
import '../providers/service_providers.dart';
import '../widgets/stage_background.dart';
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
    final photos = ref.watch(playerPhotosProvider);
    // 写真の処理（AI で顔探し）中にこの画面を離れても保存できるよう、ref ではなく notifier を持っておく
    final photosNotifier = ref.read(playerPhotosProvider.notifier);
    void setPhoto(Side side, Uint8List? bytes) {
      final next = Map.of(photosNotifier.state);
      if (bytes == null) {
        next.remove(side);
      } else {
        next[side] = bytes;
      }
      photosNotifier.state = next;
    }

    Widget nameField(Side side, TextEditingController c, String label, Color color) => Expanded(
          child: Column(
            children: [
              PhotoPickerButton(
                color: color,
                photo: photos[side],
                faceLocator: ref.watch(faceLocatorProvider),
                onChanged: (b) => setPhoto(side, b),
              ),
              const SizedBox(height: 8),
              TextField(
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
            ],
          ),
        );

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text('SELECT FIGHTERS', style: arcadeText(size: 22, color: AppColors.gold, outline: 2)),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const StageBackground(),
          Container(color: Colors.black.withOpacity(0.62)),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const Text('バトル設定（写真を設定すると、ファイターの顔がその人になります）',
                        textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        nameField(Side.left, _left, '左のプレイヤー', AppColors.left),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text('VS', style: arcadeText(size: 22, color: AppColors.gold)),
                        ),
                        nameField(Side.right, _right, '右のプレイヤー', AppColors.right),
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
                      ),
                      onPressed: _start,
                      child: Text('FIGHT!', style: arcadeText(size: 28, color: Colors.black, outline: 0)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
