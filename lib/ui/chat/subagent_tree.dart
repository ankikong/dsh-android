import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/sessions.dart';
import '../common/format.dart';
import '../theme/theme.dart';

String subagentRootId(SessionsState sessions, String id) {
  var current = id;
  final seen = <String>{};
  while (seen.add(current)) {
    final session = sessions.byId(current);
    final parent = session?.parentSessionId;
    if (parent == null || parent.isEmpty || sessions.byId(parent) == null) {
      break;
    }
    current = parent;
  }
  return current;
}

bool hasSubagentTree(SessionsState sessions, String id) {
  final root = subagentRootId(sessions, id);
  final summary = sessions.byId(root);
  if (summary?.projections.subagentCatalog?.isNotEmpty ?? false) return true;
  if (summary?.projections.agentTeam?.isEmpty == false) return true;
  return sessions.all.any((session) => session.parentSessionId == root);
}

Future<void> showSubagentTree(
  BuildContext context,
  WidgetRef ref, {
  required String sessionId,
  required ValueChanged<String> onOpen,
}) {
  final sessions = ref.read(sessionsProvider).value ?? SessionsState.empty;
  final rootId = subagentRootId(sessions, sessionId);
  final root = sessions.byId(rootId);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: _SubagentTreeSheet(
          sessions: sessions,
          rootId: rootId,
          root: root,
          onOpen: (id) {
            Navigator.of(context).pop();
            onOpen(id);
          },
        ),
      ),
    ),
  );
}

class _SubagentTreeSheet extends StatelessWidget {
  const _SubagentTreeSheet({
    required this.sessions,
    required this.rootId,
    required this.root,
    required this.onOpen,
  });

  final SessionsState sessions;
  final String rootId;
  final SessionSummary? root;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    final catalog =
        root?.projections.subagentCatalog ?? const <SubagentCatalogEntry>[];
    final children = sessions.all
        .where((s) => s.parentSessionId == rootId)
        .toList();
    final team = root?.projections.agentTeam;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('子代理', style: text.titleMedium),
          const SizedBox(height: 4),
          Text(
            root?.title ?? '当前会话',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.labelSmall?.copyWith(color: colors.textTertiary),
          ),
          const SizedBox(height: 12),
          if (children.isEmpty && catalog.isEmpty)
            Text(
              '还没有子代理',
              style: text.bodySmall?.copyWith(color: colors.textTertiary),
            ),
          for (final child in children)
            _NodeTile(
              title: child.title ?? '子代理',
              subtitle: child.running ? '运行中' : relativeTime(child.updatedAt),
              running: child.running,
              onTap: () => onOpen(child.sessionId),
            ),
          for (final entry in catalog)
            if (!children.any((s) => s.sessionId == entry.id))
              _NodeTile(
                title: entry.label ?? '子代理',
                subtitle: entry.mode == SubagentMode.external ? '外部任务' : '尚未加载',
                running: false,
                onTap: entry.mode == SubagentMode.external
                    ? null
                    : () => onOpen(entry.id),
              ),
          if (team != null && !team.isEmpty) ...[
            const SizedBox(height: 16),
            Text(
              '团队',
              style: text.labelMedium?.copyWith(color: colors.textTertiary),
            ),
            const SizedBox(height: 4),
            for (final member in team.members)
              _NodeTile(
                title: member.name,
                subtitle: member.lead ? 'Lead' : member.phase,
                running: member.phase == 'active',
                onTap: () => onOpen(member.id),
              ),
            for (final task in team.tasks.take(6))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Icon(
                      task.status == 'completed'
                          ? AppIcons.done
                          : AppIcons.todo,
                      size: 13,
                      color: task.status == 'completed'
                          ? colors.success
                          : colors.textTertiary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        task.subject,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelSmall?.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _NodeTile extends StatelessWidget {
  const _NodeTile({
    required this.title,
    required this.subtitle,
    required this.running,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool running;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        running ? AppIcons.running : AppIcons.subagents,
        size: 18,
        color: running
            ? Theme.of(context).colorScheme.primary
            : colors.textTertiary,
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitle),
      trailing: onTap == null
          ? null
          : const Icon(AppIcons.disclosure, size: 14),
      onTap: onTap,
    );
  }
}
