import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/photo/face_locator.dart';
import '../services/photo/photo_normalizer.dart';

/// 顔写真を選ぶ丸いボタン。写真があればそれを表示し、右上の × で外せる。
///
/// [faceLocator] を渡すと、AI で顔の位置を探して顔が真ん中に来るように切り抜く。
class PhotoPickerButton extends StatefulWidget {
  const PhotoPickerButton({
    super.key,
    required this.color,
    required this.photo,
    required this.onChanged,
    this.faceLocator,
    this.size = 72,
  });

  final Color color;
  final Uint8List? photo;
  final ValueChanged<Uint8List?> onChanged;
  final FaceLocator? faceLocator;
  final double size;

  @override
  State<PhotoPickerButton> createState() => _PhotoPickerButtonState();
}

class _PhotoPickerButtonState extends State<PhotoPickerButton> {
  bool _busy = false;

  Future<void> _pick() async {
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
        // AI で顔を探して切り抜くので、少し大きめに受け取る
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 90,
        preferredCameraDevice: CameraDevice.front,
      );
      if (file == null) return;
      if (mounted) setState(() => _busy = true);
      final locator = widget.faceLocator;
      final result = await preparePhoto(await file.readAsBytes(), locator: locator);
      if (result == null) {
        if (mounted) {
          messenger.showSnackBar(const SnackBar(
            content: Text('この写真は読み込めませんでした。別の写真（JPEG / PNG）を選んでください'),
          ));
        }
        return;
      }
      // 処理中に画面を離れていても写真は保存する（メッセージは出さない）
      widget.onChanged(result.bytes);
      if (locator != null && mounted) {
        messenger.showSnackBar(SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(result.aiCentered ? 'AI が顔を見つけて、顔が真ん中に来るように切り抜きました' : '顔が見つからなかったので、中央で切り抜きました'),
        ));
      }
    } catch (e) {
      debugPrint('pick photo failed: $e');
      if (mounted) messenger.showSnackBar(const SnackBar(content: Text('写真を読み込めませんでした')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    final color = widget.color;
    final size = widget.size;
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
                onTap: _busy ? null : _pick,
                child: Container(
                  margin: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: 3),
                    color: Colors.black38,
                    image: photo == null ? null : DecorationImage(image: MemoryImage(photo), fit: BoxFit.cover),
                  ),
                  child: _busy
                      ? Container(
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black54),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.faceLocator != null ? '顔を探し中' : '読み込み中',
                                style: const TextStyle(fontSize: 9, color: Colors.white),
                              ),
                            ],
                          ),
                        )
                      : photo == null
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
          if (photo != null && !_busy)
            Positioned(
              right: 0,
              top: 0,
              child: Material(
                color: Colors.black87,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => widget.onChanged(null),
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
