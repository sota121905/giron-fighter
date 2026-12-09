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

  group('PitchDetector（YIN）', () {
    test('ゆらぎと雑音があっても ±3% で推定し、オクターブを誤らない', () {
      final rnd = math.Random(7);
      for (final f0 in [85.0, 120.0, 180.0, 260.0, 350.0]) {
        final x = voice(f0, n: 1024);
        for (var i = 0; i < x.length; i++) {
          x[i] += (rnd.nextDouble() * 2 - 1) * 0.03;
        }
        final hz = PitchDetector.detect(x, 22050);
        expect(hz, isNotNull, reason: '$f0 Hz');
        expect(hz!, closeTo(f0, f0 * 0.03), reason: '$f0 Hz');
      }
    });

    test('基音より2倍音が強い声でも基音を返す', () {
      const sr = 22050.0, f0 = 110.0;
      final x = Float32List.fromList([
        for (var i = 0; i < 1024; i++)
          0.15 * math.sin(2 * math.pi * f0 * i / sr) + 0.3 * math.sin(2 * math.pi * 2 * f0 * i / sr),
      ]);
      expect(PitchDetector.detect(x, sr)!, closeTo(f0, f0 * 0.03));
    });

    test('確からしさはきれいな周期ほど高い', () {
      final clean = PitchDetector.analyze(voice(150), 22050)!;
      expect(clean.clarity, greaterThan(0.85));
    });
  });

  group('VoiceProfile', () {
    test('中央値とばらつき（外れ値に強い）', () {
      // 200Hz 付近 + 半分の高さの誤推定が少し混ざる
      final p = VoiceProfile.fromPitches([for (var i = 0; i < 20; i++) 195.0 + i % 5 * 3, 100, 101])!;
      expect(p.hz, closeTo(200, 6));
      expect(p.spread, lessThan(0.1));
    });

    test('有声フレームが少なすぎると登録できない', () {
      expect(VoiceProfile.fromPitches([200, 201, 202]), isNull);
    });

    test('判別結果に少しだけ寄せる', () {
      final p = VoiceProfile.fromPitches(List.filled(12, 200.0))!;
      final q = p.adaptTo(p.center + 0.1, rate: 0.2);
      expect(q.center - p.center, closeTo(0.02, 1e-9));
    });
  });

  group('SpeakerClassifier', () {
    final low = VoiceProfile.fromPitches([for (var i = 0; i < 20; i++) 110.0 + (i % 5) * 3])!;
    final high = VoiceProfile.fromPitches([for (var i = 0; i < 20; i++) 215.0 + (i % 5) * 5])!;

    test('フレームごとの多数決で近い方の声を選ぶ', () {
      final l = SpeakerClassifier.classifyFrames(pitchesHz: [112, 118, 109, 121, 115], left: low, right: high);
      expect(l.side, Side.left);
      final r = SpeakerClassifier.classifyFrames(pitchesHz: [210, 225, 230, 205, 218], left: low, right: high);
      expect(r.side, Side.right);
      expect(r.isSure, isTrue);
    });

    test('誤推定や雑音のフレームが少し混ざっても崩れない', () {
      // 右の人（約225Hz）の発言だが、半分の高さの誤推定と、どちらでもない雑音が混ざっている
      final d = SpeakerClassifier.classifyFrames(
        pitchesHz: [108, 220, 225, 212, 230, 380, 218, 109, 222, 216],
        left: low,
        right: high,
      );
      expect(d.side, Side.right);
    });

    test('2人の中間の高さのフレームは使わない', () {
      // 116 と 225 の幾何平均 ≒ 162。どちらからも遠いので票にしない
      final mid = SpeakerClassifier.classifyFrames(pitchesHz: [160, 162, 163, 161, 164], left: low, right: high);
      expect(mid.side, isNull);
      expect(mid.frames, 0);
      // 中間のフレームが混ざっても、残りで判別できる
      final mixed =
          SpeakerClassifier.classifyFrames(pitchesHz: [160, 162, 113, 118, 115, 120], left: low, right: high);
      expect(mixed.side, Side.left);
    });

    test('フレームが少ないときは判別しない', () {
      expect(SpeakerClassifier.classifyFrames(pitchesHz: [112, 115], left: low, right: high).side, isNull);
    });

    test('2人の声が近すぎる・登録がないときは判別しない', () {
      final a = VoiceProfile.fromPitches(List.filled(12, 150.0))!;
      final b = VoiceProfile.fromPitches(List.filled(12, 155.0))!;
      expect(SpeakerClassifier.profilesDistinguishable(a, b), isFalse);
      expect(SpeakerClassifier.classifyFrames(pitchesHz: [150, 150, 150], left: a, right: b).side, isNull);
      expect(SpeakerClassifier.classifyFrames(pitchesHz: [120, 120, 120], left: null, right: high).side, isNull);
    });

    test('判別しやすさ（d\'）は差が大きく、ばらつきが小さいほど大きい', () {
      expect(SpeakerClassifier.separability(low, high), greaterThan(2));
      final wide = VoiceProfile(center: low.center, spread: 0.3);
      expect(SpeakerClassifier.separability(wide, high), lessThan(SpeakerClassifier.separability(low, high)));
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
