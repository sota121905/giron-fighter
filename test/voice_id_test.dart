import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:giron_fighter/logic/pitch.dart';
import 'package:giron_fighter/logic/speaker_classifier.dart';
import 'package:giron_fighter/models/battle_state.dart';
import 'package:giron_fighter/models/player.dart';
import 'package:giron_fighter/models/side.dart';

/// 倍音を含む「声っぽい」波形。
Float32List voice(double f0, {double sr = 22050, int n = 1024, double amp = 0.3}) => Float32List.fromList([
      for (var i = 0; i < n; i++)
        amp *
            (math.sin(2 * math.pi * f0 * i / sr) +
                0.5 * math.sin(2 * math.pi * 2 * f0 * i / sr) +
                0.25 * math.sin(2 * math.pi * 3 * f0 * i / sr)),
    ]);

void main() {
  group('PitchDetector', () {
    for (final f0 in [100.0, 140.0, 220.0, 300.0]) {
      test('$f0 Hz を ±5% で推定', () {
        final hz = PitchDetector.detect(voice(f0), 22050)!;
        expect(hz, closeTo(f0, f0 * 0.05));
      });
    }

    test('無音・ノイズは null', () {
      expect(PitchDetector.detect(Float32List(1024), 22050), isNull);
      final rnd = math.Random(1);
      final noise = Float32List.fromList([for (var i = 0; i < 1024; i++) (rnd.nextDouble() * 2 - 1) * 0.3]);
      expect(PitchDetector.detect(noise, 22050), isNull);
    });

    test('中央値', () {
      expect(PitchDetector.median([3, 1, 2]), 2);
      expect(PitchDetector.median([4, 1, 2, 3]), 2.5);
      expect(PitchDetector.median([]), isNull);
    });
  });

  group('SpeakerClassifier', () {
    test('近い方の声を選ぶ', () {
      expect(SpeakerClassifier.classify(pitch: 120, leftProfile: 115, rightProfile: 220), Side.left);
      expect(SpeakerClassifier.classify(pitch: 210, leftProfile: 115, rightProfile: 220), Side.right);
    });

    test('ちょうど中間あたりは判別しない', () {
      // 115 と 220 の幾何平均 ≒ 159
      expect(SpeakerClassifier.classify(pitch: 159, leftProfile: 115, rightProfile: 220), isNull);
    });

    test('2人の声が近すぎる・情報がないときは判別しない', () {
      expect(SpeakerClassifier.profilesDistinguishable(150, 155), isFalse);
      expect(SpeakerClassifier.classify(pitch: 150, leftProfile: 150, rightProfile: 155), isNull);
      expect(SpeakerClassifier.classify(pitch: null, leftProfile: 115, rightProfile: 220), isNull);
      expect(SpeakerClassifier.classify(pitch: 120, leftProfile: null, rightProfile: 220), isNull);
    });
  });

  group('時間切れ', () {
    BattleState withHp(int l, int r) {
      final s = BattleState.initial();
      return s.copyWith(players: {
        Side.left: Player(side: Side.left, name: 'L', hp: l),
        Side.right: Player(side: Side.right, name: 'R', hp: r),
      });
    }

    test('HP が多い方の勝ち、同じなら引き分け', () {
      expect(withHp(60, 40).copyWith(timeUp: true).winner, Side.left);
      expect(withHp(30, 90).copyWith(timeUp: true).winner, Side.right);
      expect(withHp(50, 50).copyWith(timeUp: true).winner, isNull);
      expect(withHp(60, 40).winner, isNull); // 時間切れ前は決着していない
    });
  });
}
