import 'package:flutter/material.dart';

/// 判定される技の種類。[wireName] は LLM の JSON に出てくる文字列。
enum MoveType {
  jab('jab', '弱パンチ', 'JAB', Color(0xFFB0BEC5)),
  strongPunch('strong_punch', '強パンチ', 'STRONG PUNCH', Color(0xFFFF7043)),
  counter('counter', 'カウンター', 'COUNTER!', Color(0xFFFFD600)),
  combo('combo', 'コンボ', 'COMBO', Color(0xFF00E5FF)),
  selfDamage('self_damage', '自滅', 'SELF DAMAGE', Color(0xFFAB47BC));

  const MoveType(this.wireName, this.label, this.englishLabel, this.color);

  final String wireName;
  final String label;
  final String englishLabel;
  final Color color;

  /// JSON の文字列から技を引く。未知の値は null。
  static MoveType? fromWire(String? value) {
    if (value == null) return null;
    final normalized = value.trim().toLowerCase().replaceAll(RegExp(r'[\s-]'), '_');
    for (final m in MoveType.values) {
      if (m.wireName == normalized) return m;
    }
    return null;
  }
}
