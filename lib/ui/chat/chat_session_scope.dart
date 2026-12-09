import 'package:flutter/widgets.dart';

/// 一份回复正文属于哪个会话、相对路径从哪里起算。
///
/// 对应 dsh-Go 的 `MarkdownImageScope`（`app/lib/ui/chat/render/markdown_image.dart`）：
/// 聊天列表在 ListView 外包一层，Markdown 里的文件链接就能按这个会话
/// 打开预览；没有这层（分享/回放/测试里的独立正文）就不猜会话。
class ChatSessionScope extends InheritedWidget {
  const ChatSessionScope({
    super.key,
    required this.sessionId,
    this.baseDir,
    required super.child,
  });

  final String sessionId;

  /// 相对路径的起点：会话的 cwd；null 时由 Host 按会话工作区解释。
  final String? baseDir;

  static ChatSessionScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ChatSessionScope>();

  @override
  bool updateShouldNotify(ChatSessionScope oldWidget) =>
      sessionId != oldWidget.sessionId || baseDir != oldWidget.baseDir;
}
