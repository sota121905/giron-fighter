// 効果音をプログラムで合成して assets/sfx/*.wav に書き出す。
// 外部素材を使わないので、ライセンスを気にせず GitHub で公開できる。
//
//   dart run tool/gen_sfx.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const sampleRate = 22050;
final rand = math.Random(42);

typedef Signal = double Function(double t);

void main() {
  final dir = Directory('assets/sfx')..createSync(recursive: true);
  final sounds = <String, List<double>>{
    'jab': jab(),
    'strong': strong(),
    'counter': counter(),
    'combo': combo(),
    'self': selfDamage(),
    'ko': ko(),
    'fight': fight(),
  };
  sounds.forEach((name, samples) {
    final f = File('${dir.path}/$name.wav');
    f.writeAsBytesSync(wav(samples));
    stdout.writeln('wrote ${f.path} (${(samples.length / sampleRate).toStringAsFixed(2)}s)');
  });
}

// ------------------------------------------------------------------ 音の部品

List<double> render(double seconds, Signal s) =>
    List.generate((seconds * sampleRate).round(), (i) => s(i / sampleRate));

double env(double t, double attack, double decay) => t < attack ? t / attack : math.exp(-(t - attack) / decay);

double noise() => rand.nextDouble() * 2 - 1;

/// 周波数が下がっていくサイン波（打撃の「ドン」）
double thump(double t, double f0, double f1, double sweep) {
  final f = f1 + (f0 - f1) * math.exp(-t / sweep);
  // 位相は周波数の積分（近似）
  final phase = 2 * math.pi * (f1 * t + (f0 - f1) * sweep * (1 - math.exp(-t / sweep)));
  return math.sin(phase) * (f > 0 ? 1 : 0);
}

List<double> mix(List<List<double>> parts, {List<double>? offsets}) {
  var len = 0;
  for (var i = 0; i < parts.length; i++) {
    final off = ((offsets?[i] ?? 0) * sampleRate).round();
    len = math.max(len, off + parts[i].length);
  }
  final out = List<double>.filled(len, 0);
  for (var i = 0; i < parts.length; i++) {
    final off = ((offsets?[i] ?? 0) * sampleRate).round();
    for (var j = 0; j < parts[i].length; j++) {
      out[off + j] += parts[i][j];
    }
  }
  return out;
}

/// ローパス（1次）でノイズを丸める
List<double> lowpass(List<double> x, double cutoff) {
  final rc = 1 / (2 * math.pi * cutoff);
  final a = (1 / sampleRate) / (rc + 1 / sampleRate);
  var y = 0.0;
  return [for (final v in x) y = y + a * (v - y)];
}

// ------------------------------------------------------------------ 各効果音

List<double> hit({double size = 1}) => mix([
      render(0.25 * size, (t) => thump(t, 180, 55, 0.04) * env(t, 0.002, 0.07 * size) * 0.9),
      lowpass(render(0.12 * size, (t) => noise() * env(t, 0.001, 0.025 * size)), 3500),
    ]);

List<double> jab() => hit(size: 0.7);

List<double> strong() => mix([
      hit(size: 1.6),
      lowpass(render(0.35, (t) => noise() * env(t, 0.005, 0.09) * 0.5), 1200),
    ]);

List<double> counter() => mix([
      hit(size: 1.2),
      // 金属的な「キーン」
      render(
          0.6,
          (t) =>
              (math.sin(2 * math.pi * 1760 * t) + 0.6 * math.sin(2 * math.pi * 2637 * t)) * env(t, 0.003, 0.18) * 0.35),
    ], offsets: [
      0,
      0.02
    ]);

List<double> combo() => mix([hit(size: 0.6), hit(size: 0.7), hit(size: 0.9)], offsets: [0, 0.09, 0.18]);

List<double> selfDamage() => render(0.6, (t) {
      // 「ボヨーン」と下がる音
      final f = 520 * math.exp(-t * 2.2) + 90;
      final wobble = 1 + 0.08 * math.sin(2 * math.pi * 9 * t);
      return math.sin(2 * math.pi * f * wobble * t) * env(t, 0.01, 0.25) * 0.6;
    });

List<double> ko() => mix([
      hit(size: 3),
      lowpass(render(1.6, (t) => noise() * env(t, 0.01, 0.45) * 0.6), 600),
      render(1.6, (t) => thump(t, 90, 35, 0.3) * env(t, 0.005, 0.5) * 0.8),
    ]);

List<double> fight() => mix([
      // ゴングっぽい和音
      render(
          1.4,
          (t) =>
              (math.sin(2 * math.pi * 523 * t) +
                  0.7 * math.sin(2 * math.pi * 659 * t) +
                  0.5 * math.sin(2 * math.pi * 784 * t) +
                  0.3 * math.sin(2 * math.pi * 1046 * t)) *
              env(t, 0.005, 0.4) *
              0.3),
      hit(size: 1),
    ]);

// ------------------------------------------------------------------ WAV 書き出し

Uint8List wav(List<double> samples) {
  // ピークを揃えてクリップを防ぐ
  final peak = samples.fold<double>(0, (m, v) => math.max(m, v.abs()));
  final gain = peak > 0 ? 0.9 / peak : 1.0;
  final data = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(i * 2, (samples[i] * gain * 32767).round().clamp(-32768, 32767), Endian.little);
  }
  final header = ByteData(44);
  void str(int off, String s) {
    for (var i = 0; i < s.length; i++) {
      header.setUint8(off + i, s.codeUnitAt(i));
    }
  }

  final dataLen = data.lengthInBytes;
  str(0, 'RIFF');
  header.setUint32(4, 36 + dataLen, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little); // PCM
  header.setUint16(22, 1, Endian.little); // mono
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  str(36, 'data');
  header.setUint32(40, dataLen, Endian.little);
  return Uint8List.fromList([...header.buffer.asUint8List(), ...data.buffer.asUint8List()]);
}
