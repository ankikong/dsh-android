import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../state/connection.dart';
import '../files/files_page.dart';
import 'chat_session_scope.dart';
import 'markdown_links.dart';

/// 打开回复正文里点到的链接。
///
/// 和 dsh-Go 的 `MarkdownBody._onLinkTap` 一样分四路：
/// 1. `http/https/mailto` → 系统浏览器/邮件；
/// 2. 工作区文件 → App 内预览页；
/// 3. 裸域名 → 工作区里有同名文件就预览，否则确认后开浏览器；
/// 4. 锚点、未知 scheme 等 → 什么也不做。
Future<void> openMarkdownLink(BuildContext context, String url) async {
  final scope = ChatSessionScope.maybeOf(context);
  final target = classifyMarkdownLink(url, baseDir: scope?.baseDir);
  switch (target) {
    case MarkdownIgnoredTarget():
      return;
    case MarkdownWebTarget(:final uri):
      await _openUri(context, uri);
    case MarkdownFileTarget(:final path, :final site):
      if (scope == null) {
        // 没有会话上下文时只认明确的网址；文件链接不猜。
        if (site != null) await _confirmAndOpenSite(context, site);
        return;
      }
      if (site != null &&
          !await _isWorkspaceFile(context, scope.sessionId, path)) {
        if (context.mounted) await _confirmAndOpenSite(context, site);
        return;
      }
      if (!context.mounted) return;
      _openPreview(context, scope.sessionId, path);
  }
}

void _openPreview(BuildContext context, String sessionId, String path) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => FilePreviewPage(
        sessionId: sessionId,
        path: path,
        name: linkFileName(path),
      ),
    ),
  );
}

/// 裸域名只有在工作区里找不到同名文件时才当网址。
///
/// `workspace-file/not-regular-file` 表示那个名字是文件夹，和 dsh-Go 一样
/// 仍交给预览页说明；其余失败（离线、Host 不支持）按网址处理。
Future<bool> _isWorkspaceFile(
  BuildContext context,
  String sessionId,
  String path,
) async {
  final client = _clientOf(context);
  if (client == null) return false;
  try {
    await client.statFile(sessionId, path);
    return true;
  } on DshRemoteException catch (e) {
    return e.code == 'workspace-file/not-regular-file';
  } catch (_) {
    return false;
  }
}

DshClient? _clientOf(BuildContext context) {
  try {
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(connectionProvider).value?.client;
  } catch (_) {
    // 正文脱离了 ProviderScope（独立预览/测试）：没有 Host 可问。
    return null;
  }
}

Future<void> _confirmAndOpenSite(BuildContext context, Uri site) async {
  final host = site.host.isEmpty ? site.toString() : site.host;
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text('在浏览器打开 $host？'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialog).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialog).pop(true),
          child: const Text('打开'),
        ),
      ],
    ),
  );
  if (ok == true && context.mounted) await _openUri(context, site);
}

Future<void> _openUri(BuildContext context, Uri uri) async {
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('无法打开链接')));
  }
}
