import 'player.dart';
import 'side.dart';
import 'utterance.dart';

enum BattlePhase {
  /// 発言待ち。
  idle,

  /// どちらかが録音中。
  recording,

  /// 判定待ち。
  judging,

  /// 決着。
  ko,
}

class BattleState {
  const BattleState({
    required this.topic,
    required this.players,
    this.log = const [],
    this.combo = const {Side.left: 0, Side.right: 0},
    this.phase = BattlePhase.idle,
    this.activeSide,
    this.liveText = '',
    this.timeUp = false,
  });

  factory BattleState.initial({
    String topic = '',
    String leftName = 'PLAYER 1',
    String rightName = 'PLAYER 2',
  }) =>
      BattleState(
        topic: topic,
        players: {
          Side.left: Player(side: Side.left, name: leftName),
          Side.right: Player(side: Side.right, name: rightName),
        },
      );

  final String topic;
  final Map<Side, Player> players;
  final List<Utterance> log;
  final Map<Side, int> combo;
  final BattlePhase phase;

  /// 録音中・判定中のプレイヤー。
  final Side? activeSide;

  /// 録音中の途中経過、または判定中の発言テキスト。
  final String liveText;

  Player player(Side side) => players[side]!;
  Utterance? get lastHit => log.isEmpty ? null : log.last;

  /// 制限時間切れで終わったか。
  final bool timeUp;

  /// 勝者。K.O. ならその相手、時間切れなら HP が多い方。引き分け・続行中は null。
  Side? get winner {
    if (player(Side.left).isKo) return Side.right;
    if (player(Side.right).isKo) return Side.left;
    if (timeUp) {
      final l = player(Side.left).hp, r = player(Side.right).hp;
      if (l > r) return Side.left;
      if (r > l) return Side.right;
    }
    return null;
  }

  bool get isOver => phase == BattlePhase.ko;

  BattleState copyWith({
    Map<Side, Player>? players,
    List<Utterance>? log,
    Map<Side, int>? combo,
    BattlePhase? phase,
    Side? activeSide,
    bool clearActiveSide = false,
    String? liveText,
    bool? timeUp,
  }) =>
      BattleState(
        topic: topic,
        players: players ?? this.players,
        log: log ?? this.log,
        combo: combo ?? this.combo,
        phase: phase ?? this.phase,
        activeSide: clearActiveSide ? null : (activeSide ?? this.activeSide),
        liveText: liveText ?? this.liveText,
        timeUp: timeUp ?? this.timeUp,
      );
}
