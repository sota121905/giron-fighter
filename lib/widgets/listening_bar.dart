import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_theme.dart';
import '../models/battle_state.dart';
import '../providers/battle_controller.dart';
import '../providers/listening_controller.dart';

/// 「自動で聞き取る」モードの状態表示：聞き取り中の文字、実況中、次の番など。
class ListeningBar extends ConsumerWidget {
  const ListeningBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(listeningControllerProvider);
    final battle = ref.watch(battleControllerProvider);
    final controller = ref.read(listeningControllerProvider.notifier);

    late final IconData icon;
    late final Color color;
    late final String text;
    if (l.error != null) {
      icon = Icons.mic_off;
      color = Colors.amberAccent;
      text = l.error!;
    } else if (!l.running || !l.armed) {
      icon = Icons.mic_none;
      color = Colors.white38;
      text = battle.isOver ? '' : (l.running ? '準備OK！ FIGHT! で聞き取り開始' : 'マイクを準備しています…');
    } else if (l.muted) {
      icon = Icons.campaign;
      color = AppColors.gold;
      text = '実況中…読み上げが終わったら話してください';
    } else if (battle.phase == BattlePhase.judging) {
      icon = Icons.gavel;
      color = Colors.white70;
      text = '判定中…「${battle.liveText}」';
    } else if (l.partial.isNotEmpty) {
      icon = Icons.graphic_eq;
      color = Colors.white;
      text = '「${l.partial}」';
    } else {
      icon = Icons.mic;
      color = Colors.greenAccent;
      final who = l.mode == SpeakerMode.turns ? '（次は ${battle.player(controller.nextTurn).name} の番）' : '（声で話者を判別中）';
      text = '聞いています $who';
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.55),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.6)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: color)),
          ),
          if (l.error != null) TextButton(onPressed: controller.start, child: const Text('再試行')),
        ],
      ),
    );
  }
}
