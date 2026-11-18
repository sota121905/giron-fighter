import 'side.dart';

class Player {
  const Player({
    required this.side,
    required this.name,
    this.hp = maxHp,
  });

  static const int maxHp = 100;

  final Side side;
  final String name;
  final int hp;

  bool get isKo => hp <= 0;
  double get hpRatio => (hp / maxHp).clamp(0.0, 1.0);

  Player copyWith({int? hp}) => Player(side: side, name: name, hp: hp ?? this.hp);
}
