import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../common/backdrop.dart';
import '../files/files_page.dart';
import '../theme/theme.dart';
import 'chat_session_scope.dart';
import 'markdown_links.dart';

/// 回复正文里 `![alt](url)` 的来源。
sealed class MarkdownImageSource {
  const MarkdownImageSource();
}

final class MarkdownNetworkImage extends MarkdownImageSource {
  const MarkdownNetworkImage(this.uri);

  final Uri uri;
}

final class MarkdownDataImage extends MarkdownImageSource {
  const MarkdownDataImage(this.url);

  final String url;
}

final class MarkdownWorkspaceImage extends MarkdownImageSource {
  const MarkdownWorkspaceImage(this.path);

  final String path;
}

final class MarkdownUnsupportedImage extends MarkdownImageSource {
  const MarkdownUnsupportedImage(this.url);

  final String url;
}

/// 和 dsh-Go 的 `imageSourceOf` 一样：http/https 走网络，`data:` 内嵌，
/// 其余按工作区路径解析（相对会话 cwd）；未知 scheme 不加载。
MarkdownImageSource classifyMarkdownImage(String url, {String? baseDir}) {
  var target = url.trim();
  if (target.startsWith('<') && target.endsWith('>')) {
    target = target.substring(1, target.length - 1).trim();
  }
  final lower = target.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    final uri = Uri.tryParse(target);
    if (uri != null && uri.host.isNotEmpty) return MarkdownNetworkImage(uri);
    return MarkdownUnsupportedImage(target);
  }
  if (lower.startsWith('data:image/')) return MarkdownDataImage(target);
  final path = resolveWorkspaceLink(target, baseDir: baseDir);
  if (path != null) return MarkdownWorkspaceImage(path);
  return MarkdownUnsupportedImage(target);
}

/// 数据 URL 解码；失败或过大返回 null。结果按 URL 缓存，重复点开不重复解码。
Uint8List? cachedDataImage(String url) {
  final hit = _dataImages.remove(url);
  if (hit != null) {
    _dataImages[url] = hit;
    return hit;
  }
  final bytes = _decodeDataImage(url);
  if (bytes == null) return null;
  _dataImages[url] = bytes;
  if (_dataImages.length > 4) _dataImages.remove(_dataImages.keys.first);
  return bytes;
}

Uint8List? _decodeDataImage(String url) {
  if (!url.toLowerCase().startsWith('data:image/')) return null;
  final comma = url.indexOf(',');
  if (comma < 0) return null;
  final payload = url.substring(comma + 1);
  // 一张回复里的内嵌图不应把手机内存吃光。
  if (payload.length > 8 * 1024 * 1024) return null;
  try {
    final header = url.substring(5, comma).toLowerCase();
    if (header.endsWith(';base64')) return base64Decode(payload);
    return Uint8List.fromList(Uri.decodeComponent(payload).codeUnits);
  } catch (_) {
    return null;
  }
}

final _dataImages = <String, Uint8List>{};

/// 聊天正文里的一张图片：只画一行文件名，点击后才进入预览页。
///
/// 之前内联加载会在流式滚动时解码大截图，列表明显卡顿；现在和工作区文件
/// 一样，正文只留一个可点的入口，图片读取/解码发生在预览页。
class MarkdownImage extends StatelessWidget {
  const MarkdownImage({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final scope = ChatSessionScope.maybeOf(context);
    final source = classifyMarkdownImage(url, baseDir: scope?.baseDir);
    switch (source) {
      case MarkdownUnsupportedImage():
        return const _ImageNotice(message: '图片无法预览');
      case MarkdownNetworkImage(:final uri):
        return _ImageLink(
          label: _nameOfUri(uri),
          subtitle: uri.host,
          onTap: () => _open(
            context,
            ImagePreviewPage(
              title: _nameOfUri(uri),
              subtitle: uri.toString(),
              provider: NetworkImage(uri.toString()),
            ),
          ),
        );
      case MarkdownDataImage(:final url):
        return _ImageLink(
          label: '内嵌图片',
          subtitle: 'data:image',
          onTap: () => _openData(context, url),
        );
      case MarkdownWorkspaceImage(:final path):
        if (scope == null) return const _ImageNotice(message: '图片无法预览');
        return _ImageLink(
          label: linkFileName(path),
          subtitle: '工作区图片',
          onTap: () => _open(
            context,
            FilePreviewPage(
              sessionId: scope.sessionId,
              path: path,
              name: linkFileName(path),
            ),
          ),
        );
    }
  }

  void _openData(BuildContext context, String url) {
    final bytes = cachedDataImage(url);
    if (bytes == null) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('图片数据无法解析')));
      return;
    }
    _open(
      context,
      ImagePreviewPage(
        title: '内嵌图片',
        subtitle: 'data:image',
        provider: MemoryImage(bytes),
      ),
    );
  }

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }
}

String _nameOfUri(Uri uri) {
  final name = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
  return name.isEmpty ? uri.host : name;
}

/// 正文里的图片入口：一行图标 + 文件名，右侧箭头，点击进预览页。
class _ImageLink extends StatelessWidget {
  const _ImageLink({
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = DshSurfaces.of(context);
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 360),
        padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
        decoration: BoxDecoration(
          color: surfaces.card.fill,
          borderRadius: BorderRadius.circular(AppShape.sm),
          border: Border.all(color: surfaces.card.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppIcons.image, size: 18, color: colors.textTertiary),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelLarge,
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(AppIcons.disclosure, size: 14, color: colors.textDisabled),
          ],
        ),
      ),
    );
  }
}

/// 网络图 / 内嵌图的独立预览页；工作区图沿用 [FilePreviewPage]。
class ImagePreviewPage extends StatelessWidget {
  const ImagePreviewPage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.provider,
  });

  final String title;
  final String subtitle;
  final ImageProvider provider;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: DshBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '返回',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(AppIcons.back),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleSmall,
                          ),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.monoLabel(
                              color: colors.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 5,
                  child: Center(
                    child: Image(
                      image: provider,
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, progress) {
                        if (progress == null) return child;
                        return const SizedBox.square(
                          dimension: 28,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        );
                      },
                      errorBuilder: (context, error, stack) => Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              AppIcons.imageBroken,
                              size: 30,
                              color: colors.textDisabled,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '图片无法显示',
                              style: text.bodySmall,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '返回后重新点开试试。',
                              style: text.labelSmall?.copyWith(
                                color: colors.textTertiary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 无法识别的图片目标：一行不占位的提示。
class _ImageNotice extends StatelessWidget {
  const _ImageNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.codeWellBg,
        borderRadius: BorderRadius.circular(AppShape.sm),
        border: Border.all(color: colors.codeWellBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.imageBroken, size: 18, color: colors.textTertiary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              message,
              style: text.labelSmall?.copyWith(color: colors.textTertiary),
            ),
          ),
        ],
      ),
    );
  }
}
