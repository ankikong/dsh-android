import 'package:dsh_client/dsh_client.dart' show Workspace;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/sessions.dart';
import '../common/backdrop.dart';
import '../common/glass_card.dart';
import '../theme/theme.dart';

class WorkspacesPage extends ConsumerWidget {
  const WorkspacesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sessionsProvider).value;
    final workspaces = state?.workspaces ?? const <Workspace>[];
    final text = Theme.of(context).textTheme;
    final colors = DshColors.of(context);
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
                    Text('工作区', style: text.titleMedium),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                      children: [
                        GlassCard(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            children: [
                              if (workspaces.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.all(18),
                                  child: Text(
                                    '还没有工作区。工作区是一个可复用的目录，新建会话时可以绑定它。',
                                    style: text.bodySmall?.copyWith(
                                      color: colors.textTertiary,
                                    ),
                                  ),
                                ),
                              for (final workspace in workspaces)
                                ListTile(
                                  leading: const Icon(AppIcons.folderOpen),
                                  title: Text(
                                    workspace.title.isEmpty
                                        ? workspace.path
                                        : workspace.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    '${workspace.path} · ${workspace.sessionIds.length} 个会话',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: PopupMenuButton<String>(
                                    onSelected: (action) async {
                                      if (action == 'rename') {
                                        final title = await _askText(
                                          context,
                                          title: '重命名工作区',
                                          initial: workspace.title,
                                          hint: '工作区名称',
                                        );
                                        if (title == null ||
                                            title.trim().isEmpty) {
                                          return;
                                        }
                                        try {
                                          await ref
                                              .read(sessionsProvider.notifier)
                                              .renameWorkspace(
                                                workspace.workspaceId,
                                                title.trim(),
                                              );
                                        } catch (e) {
                                          if (context.mounted) {
                                            _toast(context, '重命名失败：$e');
                                          }
                                        }
                                      } else if (action == 'delete') {
                                        final ok = await _confirm(
                                          context,
                                          '移除这个工作区？',
                                          '只移除注册，目录和会话不会被删除。',
                                        );
                                        if (!ok) return;
                                        try {
                                          await ref
                                              .read(sessionsProvider.notifier)
                                              .deleteWorkspace(
                                                workspace.workspaceId,
                                              );
                                        } catch (e) {
                                          if (context.mounted) {
                                            _toast(context, '移除失败：$e');
                                          }
                                        }
                                      }
                                    },
                                    itemBuilder: (context) => const [
                                      PopupMenuItem(
                                        value: 'rename',
                                        child: Text('重命名'),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text('移除'),
                                      ),
                                    ],
                                  ),
                                ),
                              ListTile(
                                leading: const Icon(AppIcons.add),
                                title: const Text('添加工作区'),
                                subtitle: const Text('输入主机上的绝对路径'),
                                onTap: () async {
                                  final path = await _askText(
                                    context,
                                    title: '添加工作区',
                                    hint: '/home/you/project',
                                  );
                                  if (path == null || path.trim().isEmpty) {
                                    return;
                                  }
                                  try {
                                    final result = await ref
                                        .read(sessionsProvider.notifier)
                                        .createWorkspace(path.trim());
                                    if (context.mounted && !result.created) {
                                      _toast(context, '这个目录已经在工作区里了。');
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      _toast(context, '添加失败：$e');
                                    }
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          '工作区只影响新建会话的默认目录；已有会话的 cwd 不变。',
                          style: text.labelSmall?.copyWith(
                            color: colors.textDisabled,
                          ),
                        ),
                      ],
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

  static void _toast(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  static Future<String?> _askText(
    BuildContext context, {
    required String title,
    String initial = '',
    required String hint,
  }) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  static Future<bool> _confirm(
    BuildContext context,
    String title,
    String body,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    return result == true;
  }
}
