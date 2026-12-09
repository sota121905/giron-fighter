import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/photo/photo_normalizer.dart';

/// 顔写真を選ぶ丸いボタン。写真があればそれを表示し、右上の × で外せる。
class PhotoPickerButton extends StatelessWidget {
  const PhotoPickerButton({
    super.key,
    required this.color,
    required this.photo,
    required this.onChanged,
    this.size = 72,
  });

  final Color color;
  final Uint8List? photo;
  final ValueChanged<Uint8List?> onChanged;
  final double size;

  Future<void> _pick(BuildContext context) async {
    // Android はカメラかアルバムを選べる。Web はファイル選択（スマホのブラウザならカメラも選べる）
    final isAndroid = Theme.of(context).platform == TargetPlatform.android;
    final messenger = ScaffoldMessenger.of(context);
    final Future<ImageSource?> sourceFuture = isAndroid
        ? showModalBottomSheet<ImageSource>(
            context: context,
            builder: (ctx) => SafeArea(
              child: Wrap(children: [
                ListTile(
                  leading: const Icon(Icons.photo_camera),
                  title: const Text('カメラで撮る'),
                  onTap: () => Navigator.pop(ctx, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library),
                  title: const Text('アルバムから選ぶ'),
                  onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                ),
              ]),
            ),
          )
        : Future.value(ImageSource.gallery);
    final source = await sourceFuture;
    if (source == null) return;
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
        preferredCameraDevice: CameraDevice.front,
      );
      if (file == null) return;
      final bytes = await normalizePhoto(await file.readAsBytes());
      if (bytes == null) {
        messenger.showSnackBar(const SnackBar(
          content: Text('この写真は読み込めませんでした。別の写真（JPEG / PNG）を選んでください'),
        ));
        return;
      }
      onChanged(bytes);
    } catch (e) {
      debugPrint('pick photo failed: $e');
      messenger.showSnackBar(const SnackBar(content: Text('写真を読み込めませんでした')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = this.photo;
    return SizedBox(
      width: size + 8,
      height: size + 8,
      child: Stack(
        children: [
          Positioned.fill(
            child: Tooltip(
              message: photo == null ? '顔写真を設定' : '写真を変更',
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _pick(context),
                child: Container(
                  margin: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: 3),
                    color: Colors.black38,
                    image: photo == null ? null : DecorationImage(image: MemoryImage(photo), fit: BoxFit.cover),
                  ),
                  child: photo == null
                      ? Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_a_photo, color: color),
                            const Text('写真', style: TextStyle(fontSize: 11, color: Colors.white70)),
                          ],
                        )
                      : null,
                ),
              ),
            ),
          ),
          if (photo != null)
            Positioned(
              right: 0,
              top: 0,
              child: Material(
                color: Colors.black87,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => onChanged(null),
                  child: const Padding(
                    padding: EdgeInsets.all(3),
                    child: Icon(Icons.close, size: 16, color: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
