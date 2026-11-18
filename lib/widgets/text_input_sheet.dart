import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../models/side.dart';

/// テキストで発言するためのシート。送信された文字列を返す（キャンセルなら null）。
Future<String?> showTextInputSheet(
  BuildContext context, {
  required Side side,
  required String playerName,
  String initialText = '',
  String? message,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    builder: (_) => _TextInputSheet(
      side: side,
      playerName: playerName,
      initialText: initialText,
      message: message,
    ),
  );
}

class _TextInputSheet extends StatefulWidget {
  const _TextInputSheet({
    required this.side,
    required this.playerName,
    required this.initialText,
    this.message,
  });

  final Side side;
  final String playerName;
  final String initialText;
  final String? message;

  @override
  State<_TextInputSheet> createState() => _TextInputSheetState();
}

class _TextInputSheetState extends State<_TextInputSheet> {
  late final TextEditingController _c = TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _send() {
    final t = _c.text.trim();
    if (t.isEmpty) return;
    Navigator.of(context).pop(t);
  }

  @override
  Widget build(BuildContext context) {
    final color = AppColors.of(widget.side);
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.playerName} の発言',
            style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 18),
          ),
          if (widget.message != null) ...[
            const SizedBox(height: 4),
            Text(widget.message!, style: const TextStyle(color: Colors.amberAccent)),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            autofocus: true,
            minLines: 2,
            maxLines: 5,
            maxLength: 300,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            decoration: InputDecoration(
              hintText: '例：でもそれって、データで裏付けられてるんですか？',
              focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: color, width: 2)),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: color,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _send,
            icon: const Icon(Icons.sports_mma),
            label: const Text('この発言で攻撃！', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ),
        ],
      ),
    );
  }
}
