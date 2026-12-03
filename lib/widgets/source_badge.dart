import 'package:flutter/material.dart';

import '../models/judge_result.dart';

/// 判定の出どころ（AI判定／簡易判定）を示す小さなバッジ。
class SourceBadge extends StatelessWidget {
  const SourceBadge({super.key, required this.source, this.fontSize = 11});

  final JudgeSource source;
  final double fontSize;

  Color get _color => switch (source) {
        JudgeSource.llm => const Color(0xFF64FFDA),
        JudgeSource.offline => const Color(0xFFFFB74D),
        JudgeSource.debug => Colors.white54,
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.6),
        border: Border.all(color: _color),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        source.label,
        style: TextStyle(fontSize: fontSize, color: _color, fontWeight: FontWeight.bold),
      ),
    );
  }
}
