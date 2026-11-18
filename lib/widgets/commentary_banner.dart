import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../models/side.dart';
import '../models/utterance.dart';

/// 画面下部の実況字幕。
class CommentaryBanner extends StatelessWidget {
  const CommentaryBanner({super.key, required this.hit, this.onSwap});

  final Utterance? hit;

  /// 話者の入れ替え（自動判別が間違えたとき）。null なら非表示。
  final VoidCallback? onSwap;

  @override
  Widget build(BuildContext context) {
    final hit = this.hit;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (child, anim) => SlideTransition(
        position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(anim),
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: hit == null
          ? const SizedBox.shrink(key: ValueKey('none'))
          : Container(
              key: ValueKey(hit.id),
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.75),
                border: Border.all(color: AppColors.gold, width: 2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.mic_external_on, size: 16, color: AppColors.gold),
                      const SizedBox(width: 6),
                      Text('実況', style: TextStyle(color: AppColors.gold.withOpacity(0.9), fontSize: 12)),
                      const Spacer(),
                      if (onSwap != null)
                        TextButton.icon(
                          onPressed: onSwap,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: Colors.white70,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          icon: const Icon(Icons.swap_horiz, size: 18),
                          label: Text('逆！（${hit.speaker == Side.left ? '右' : '左'}の発言に直す）',
                              style: const TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hit.result.commentary,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, height: 1.3),
                  ),
                  if (hit.result.reason.isNotEmpty)
                    Text(
                      '判定：${hit.result.reason}',
                      style: const TextStyle(fontSize: 12, color: Colors.white60),
                    ),
                ],
              ),
            ),
    );
  }
}
