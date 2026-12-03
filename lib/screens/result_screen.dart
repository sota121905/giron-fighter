import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_theme.dart';
import '../logic/battle_stats.dart';
import '../models/battle_state.dart';
import '../models/move_type.dart';
import '../models/side.dart';
import '../models/utterance.dart';
import '../providers/battle_controller.dart';
import '../widgets/source_badge.dart';
import '../widgets/stage_background.dart';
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
      body: Stack(
        fit: StackFit.expand,
        children: [
          const StageBackground(),
          Container(color: Colors.black.withOpacity(0.6)),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Center(
                      child: Text(
                        state.timeUp ? 'TIME UP' : 'K.O.',
                        style: arcadeText(size: 20, color: Colors.white70, outline: 1.5, letterSpacing: 4),
                      ),
                    ),
                    Center(
                      child: Text(
                        winner == null ? 'DRAW' : 'WINNER',
                        style: arcadeText(size: 36, color: AppColors.gold, outline: 3, letterSpacing: 4),
                      ),
                    ),
                    if (winner != null)
                      Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            state.player(winner).name,
                            style: arcadeText(size: 60, color: AppColors.of(winner), outline: 4),
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    _StatsTable(state: state),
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
        ],
      ),
    );
  }
}

/// 左右の成績を並べた表。
class _StatsTable extends StatelessWidget {
  const _StatsTable({required this.state});
  final BattleState state;

  @override
  Widget build(BuildContext context) {
    final l = BattleStats.summary(state.log, Side.left);
    final r = BattleStats.summary(state.log, Side.right);

    TableRow row(String label, String a, String b, {Color? color}) => TableRow(children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child:
                Text(a, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(label, textAlign: TextAlign.center, style: TextStyle(color: color ?? Colors.white70)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child:
                Text(b, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
        ]);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.5),
        border: Border.all(color: AppColors.gold, width: 2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Table(
        columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth(3), 2: FlexColumnWidth(2)},
        children: [
          TableRow(children: [
            for (final s in [Side.left, null, Side.right])
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: s == null
                    ? const SizedBox.shrink()
                    : Text(
                        state.player(s).name,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.of(s), fontWeight: FontWeight.w900, fontSize: 16),
                      ),
              ),
          ]),
          row('残りHP', '${state.player(Side.left).hp}', '${state.player(Side.right).hp}'),
          row('与えたダメージ', '${l.damageDealt}', '${r.damageDealt}'),
          row('発言数', '${l.utterances}', '${r.utterances}'),
          for (final m in MoveType.values) row(m.label, '${l.moveCounts[m]}', '${r.moveCounts[m]}', color: m.color),
          row('最大コンボ', '${l.maxCombo}', '${r.maxCombo}'),
        ],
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
              SourceBadge(source: u.result.source),
              const SizedBox(width: 8),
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
