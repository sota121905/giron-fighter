import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_theme.dart';
import '../logic/battle_stats.dart';
import '../models/battle_state.dart';
import '../models/utterance.dart';
import '../providers/battle_controller.dart';
import 'setup_screen.dart';

class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(battleControllerProvider);
    final winner = state.winner;
    final mvp = BattleStats.mvp(state.log);
    final counter = BattleStats.bestCounter(state.log);

    return Scaffold(
      appBar: AppBar(
        title: const Text('RESULT'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: Text(
                    winner == null ? 'DRAW' : 'WINNER',
                    style: TextStyle(
                        fontSize: 18, letterSpacing: 6, color: AppColors.gold, shadows: outlineShadows(width: 1)),
                  ),
                ),
                if (winner != null)
                  Center(
                    child: Text(
                      state.player(winner).name,
                      style: TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                        color: AppColors.of(winner),
                        shadows: outlineShadows(width: 3),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                _HighlightCard(title: 'MVP発言', icon: Icons.emoji_events, hit: mvp, state: state),
                _HighlightCard(title: 'ベストカウンター', icon: Icons.bolt, hit: counter, state: state),
                const SizedBox(height: 16),
                Text('バトルログ（${state.log.length}発言）', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                for (final u in state.log) _LogTile(u: u, state: state),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
                        child: const Text('タイトルへ'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute(builder: (_) => const SetupScreen()),
                        ),
                        child: const Text('もう一度'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HighlightCard extends StatelessWidget {
  const _HighlightCard({required this.title, required this.icon, required this.hit, required this.state});

  final String title;
  final IconData icon;
  final Utterance? hit;
  final BattleState state;

  @override
  Widget build(BuildContext context) {
    final hit = this.hit;
    return Card(
      child: ListTile(
        leading: Icon(icon, color: AppColors.gold, size: 32),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: hit == null
            ? const Text('該当なし')
            : Text(
                '${state.player(hit.speaker).name}：「${hit.text}」\n'
                '${hit.result.move.label} ${hit.appliedDamage}ダメージ',
              ),
        isThreeLine: hit != null,
      ),
    );
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.u, required this.state});

  final Utterance u;
  final BattleState state;

  @override
  Widget build(BuildContext context) {
    final move = u.result.move;
    final speakerColor = AppColors.of(u.speaker);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(left: BorderSide(color: speakerColor, width: 4)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('#${u.id} ', style: const TextStyle(color: Colors.white54)),
              Text(state.player(u.speaker).name, style: TextStyle(color: speakerColor, fontWeight: FontWeight.bold)),
              const Spacer(),
              Text(
                '${move.label}  ${u.target == u.speaker ? '自分に' : ''}-${u.appliedDamage}'
                '${u.comboCount >= 2 ? '  (${u.comboCount}コンボ)' : ''}',
                style: TextStyle(color: move.color, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('「${u.text}」'),
          if (u.result.reason.isNotEmpty)
            Text(u.result.reason, style: const TextStyle(fontSize: 12, color: Colors.white54)),
        ],
      ),
    );
  }
}
