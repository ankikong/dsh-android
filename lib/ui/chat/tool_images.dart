import 'dart:typed_data';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/attachments.dart';
import '../theme/theme.dart';

/// Image result previews inside an expanded `read_image` / image-read row.
/// Tap a thumbnail to open a full-screen zoomable view.
class ToolImagesPreview extends StatelessWidget {
  const ToolImagesPreview({
    super.key,
    required this.sessionId,
    required this.images,
  });

  final String sessionId;
  final List<ImageAttachment> images;

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '图片',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: DshColors.of(context).textTertiary),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final image in images)
                _ToolImageThumbnail(sessionId: sessionId, attachment: image),
            ],
          ),
        ],
      ),
    );
  }
}

class _ToolImageThumbnail extends ConsumerWidget {
  const _ToolImageThumbnail({
    required this.sessionId,
    required this.attachment,
  });

  final String sessionId;
  final ImageAttachment attachment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = ToolImageKey(sessionId, attachment);
    final bytes = ref.watch(toolImageProvider(key));
    return bytes.when(
      loading: () => Container(
        width: 140,
        height: 100,
        decoration: BoxDecoration(
          color: DshColors.of(context).codeWellBg,
          borderRadius: BorderRadius.circular(AppShape.sm),
        ),
        alignment: Alignment.center,
        child: const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 1.5),
        ),
      ),
      error: (error, _) => Container(
        width: 140,
        height: 100,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: DshColors.of(context).codeWellBg,
          borderRadius: BorderRadius.circular(AppShape.sm),
        ),
        alignment: Alignment.center,
        child: Text(
          '图片加载失败',
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: DshColors.of(context).textDisabled),
        ),
      ),
      data: (data) => GestureDetector(
        onTap: () => _open(context, data),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppShape.sm),
          child: Image.memory(
            data,
            width: 180,
            height: 140,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const SizedBox(
              width: 180,
              height: 140,
              child: Center(child: Text('无法解码图片')),
            ),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context, Uint8List data) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 5,
                child: Center(child: Image.memory(data, fit: BoxFit.contain)),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: SafeArea(
                child: IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
