import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../models/move_type.dart';

enum Sfx {
  jab('sfx/jab.wav'),
  strong('sfx/strong.wav'),
  counter('sfx/counter.wav'),
  combo('sfx/combo.wav'),
  self('sfx/self.wav'),
  ko('sfx/ko.wav'),
  fight('sfx/fight.wav');

  const Sfx(this.asset);
  final String asset;

  static Sfx forMove(MoveType m) => switch (m) {
        MoveType.jab => Sfx.jab,
        MoveType.strongPunch => Sfx.strong,
        MoveType.counter => Sfx.counter,
        MoveType.combo => Sfx.combo,
        MoveType.selfDamage => Sfx.self,
      };
}

/// 効果音の再生。音が重なってもよいように数個のプレイヤーを順番に使う。
class SfxService {
  SfxService({int poolSize = 3}) : _players = List.generate(poolSize, (_) => AudioPlayer());

  final List<AudioPlayer> _players;
  var _next = 0;

  Future<void> play(Sfx sfx) async {
    final p = _players[_next];
    _next = (_next + 1) % _players.length;
    try {
      await p.stop();
      await p.play(AssetSource(sfx.asset));
    } catch (e) {
      debugPrint('SFX failed: $e');
    }
  }

  Future<void> dispose() async {
    for (final p in _players) {
      await p.dispose();
    }
  }
}
