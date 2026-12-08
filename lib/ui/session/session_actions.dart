import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/sessions.dart';
import '../theme/theme.dart';
import '../files/files_page.dart';
import '../terminal/terminal_page.dart';

Future<void> showSessionActions(
  BuildContext context,
  WidgetRef ref,
  String sessionId,
) async {
  final value = ref.read(sessionsProvider).value;
  final session = value?.byId(sessionId);
  if (session == null) return;
  final isArchived = value?.archived.contains(sessionId) ?? false;
  final canDelete = await ref.read(sessionsProvider.notifier).canDelete();
  if (!context.mounted) return;
  final action = await showModalBottomSheet<_Action>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final colors = DshColors.of(context);
      final text = Theme.of(context).textTheme;
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  session.title ?? '新会话',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(AppIcons.folderOpen),
              title: const Text('工作区文件'),
              onTap: () => Navigator.of(context).pop(_Action.files),
            ),
            ListTile(
              leading: const Icon(AppIcons.terminal),
              title: const Text('终端'),
              onTap: () => Navigator.of(context).pop(_Action.terminal),
            ),
            ListTile(
              leading: const Icon(AppIcons.edit),
              title: const Text('重命名'),
              onTap: () => Navigator.of(context).pop(_Action.rename),
            ),
            ListTile(
              leading: Icon(isArchived ? AppIcons.unarchive : AppIcons.archive),
              title: Text(isArchived ? '取消归档' : '归档'),
              onTap: () => Navigator.of(context).pop(_Action.toggleArchive),
            ),
            if (canDelete)
              ListTile(
                leading: Icon(AppIcons.remove, color: colors.danger),
                title: Text('永久删除', style: TextStyle(color: colors.danger)),
                onTap: () => Navigator.of(context).pop(_Action.delete),
              ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _Action.files:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => FilesPage(sessionId: sessionId),
        ),
      );
    case _Action.terminal:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TerminalPage(sessionId: sessionId),
        ),
      );
    case _Action.rename:
      final title = await _askTitle(context, session.title ?? '');
      if (title == null || title.trim().isEmpty || !context.mounted) return;
      try {
        await ref
            .read(sessionsProvider.notifier)
            .rename(sessionId, title.trim());
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('重命名失败：$e')));
        }
      }
    case _Action.toggleArchive:
      try {
        if (isArchived) {
          await ref.read(sessionsProvider.notifier).unarchive(sessionId);
        } else {
          await ref.read(sessionsProvider.notifier).archive(sessionId);
          if (ref.read(selectedSessionProvider) == sessionId) {
            ref.read(selectedSessionProvider.notifier).clear();
          }
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('归档失败：$e')));
        }
      }
    case _Action.delete:
      final ok = await _confirmDelete(context);
      if (!ok || !context.mounted) return;
      try {
        await ref.read(sessionsProvider.notifier).deletePermanently(sessionId);
        if (ref.read(selectedSessionProvider) == sessionId) {
          ref.read(selectedSessionProvider.notifier).clear();
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('删除失败：$e')));
        }
      }
  }
}

enum _Action { files, terminal, rename, toggleArchive, delete }

Future<String?> _askTitle(BuildContext context, String initial) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('重命名会话'),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 120,
        decoration: const InputDecoration(hintText: '会话标题'),
        onSubmitted: (v) => Navigator.of(context).pop(v),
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

Future<bool> _confirmDelete(BuildContext context) async {
  final colors = DshColors.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('永久删除这个会话？'),
      content: const Text('会话记录会从主机上删除，不能恢复。子代理会话也会一并删除。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: colors.danger,
            foregroundColor: colors.onDanger,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  return result == true;
}
