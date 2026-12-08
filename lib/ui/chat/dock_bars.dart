import 'package:dsh_client/dsh_client.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/chat.dart';

import '../theme/theme.dart';

String _firstLine(String text) {
  for (final line in text.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isNotEmpty) return trimmed;
  }
  return text.trim();
}

/// Todo list dock above the composer (dsh-Go's TodoDock).
class TodoDockBar extends StatefulWidget {
  const TodoDockBar({super.key, required this.todos, this.onHistory});

  final List<TodoItem> todos;
  final VoidCallback? onHistory;

  @override
  State<TodoDockBar> createState() => _TodoDockBarState();
}

class _TodoDockBarState extends State<TodoDockBar> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    final done = widget.todos.where((t) => t.status == 'completed').length;
    final total = widget.todos.length;
    final current =
        widget.todos.where((t) => t.status == 'in_progress').firstOrNull ??
        widget.todos.where((t) => t.status != 'completed').firstOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
      child: GlassSurface(
        tier: GlassTier.chrome,
        borderRadius: AppShape.radiusLg,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(AppShape.sm),
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Icon(AppIcons.todo, size: 17, color: colors.textTertiary),
                    const SizedBox(width: 7),
                    Text(
                      '$done/$total',
                      style: text.labelMedium?.copyWith(
                        color: colors.textTertiary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        done == total
                            ? '全部完成'
                            : current == null
                            ? '待办'
                            : current.content,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelMedium,
                      ),
                    ),
                    if (widget.onHistory != null)
                      IconButton(
                        tooltip: '待办历史',
                        onPressed: widget.onHistory,
                        padding: const EdgeInsets.only(left: 4),
                        constraints: const BoxConstraints.tightFor(
                          width: 28,
                          height: 28,
                        ),
                        icon: Icon(
                          AppIcons.history,
                          size: 15,
                          color: colors.textTertiary,
                        ),
                      ),
                    Icon(
                      _open ? AppIcons.collapse : AppIcons.expand,
                      size: 13,
                      color: colors.textDisabled,
                    ),
                  ],
                ),
              ),
            ),
            if (_open)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Column(
                    children: [
                      for (final todo in widget.todos)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                todo.status == 'completed'
                                    ? AppIcons.done
                                    : todo.status == 'in_progress'
                                    ? AppIcons.running
                                    : AppIcons.pending,
                                size: 14,
                                color: todo.status == 'completed'
                                    ? colors.success
                                    : todo.status == 'in_progress'
                                    ? Theme.of(context).colorScheme.primary
                                    : colors.textDisabled,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  todo.content,
                                  style: text.labelSmall?.copyWith(
                                    color: todo.status == 'completed'
                                        ? colors.textDisabled
                                        : colors.textTertiary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Goal dock above the composer (dsh-Go's GoalDock).
class GoalDockBar extends StatelessWidget {
  const GoalDockBar({super.key, required this.goal, required this.sessionId});

  final GoalProjection goal;
  final String sessionId;

  @override
  Widget build(BuildContext context) {
    // dsh-Go hides a finished goal; it stays in the log for history only.
    if (goal.goal.phase == GoalPhase.complete) return const SizedBox.shrink();
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    final phase = switch (goal.goal.phase) {
      GoalPhase.active => null,
      GoalPhase.paused => '已暂停',
      GoalPhase.blocked => '受阻',
      GoalPhase.complete => '已完成',
    };
    final tone = goal.goal.phase == GoalPhase.blocked
        ? colors.warning
        : goal.goal.phase == GoalPhase.paused
        ? colors.textTertiary
        : Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
      child: GlassSurface(
        tier: GlassTier.chrome,
        borderRadius: AppShape.radiusLg,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        onTap: () => _showSheet(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Icon(AppIcons.goal, size: 16, color: tone),
              const SizedBox(width: 7),
              Text('目标', style: text.labelMedium),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _firstLine(goal.goal.objective),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelSmall?.copyWith(color: colors.textTertiary),
                ),
              ),
              if (phase != null) ...[
                Text(phase, style: text.labelSmall?.copyWith(color: tone)),
                const SizedBox(width: 4),
              ],
              Icon(AppIcons.more, size: 15, color: colors.textTertiary),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showSheet(BuildContext context) async {
    final colors = DshColors.of(context);
    final canResume =
        goal.goal.phase == GoalPhase.paused ||
        goal.goal.phase == GoalPhase.blocked;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('目标', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              SelectableText(
                goal.goal.objective,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(height: 1.6),
              ),
              const SizedBox(height: 12),
              Text(
                [
                  '${goal.roundsStarted}/${goal.goal.maxGoalRounds} 轮',
                  if (goal.goal.blockedReason case final reason?)
                    reason.message,
                ].join(' · '),
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: colors.textTertiary),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop('edit'),
                    child: const Text('编辑'),
                  ),
                  if (canResume)
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop('resume'),
                      child: const Text('恢复'),
                    )
                  else
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop('pause'),
                      child: const Text('暂停'),
                    ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop('clear'),
                    child: const Text('清除'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    final chat = ProviderScope.containerOf(context)
        .read(chatProvider(sessionId).notifier);
    try {
      switch (action) {
        case 'edit':
          final text = await showDialog<String>(
            context: context,
            builder: (context) {
              final controller = TextEditingController(
                text: goal.goal.objective,
              );
              return AlertDialog(
                title: const Text('编辑目标'),
                content: TextField(
                  controller: controller,
                  minLines: 3,
                  maxLines: 8,
                  autofocus: true,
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
              );
            },
          );
          if (text == null || text.trim().isEmpty) return;
          await chat.editGoal(text.trim());
        case 'pause':
          await chat.pauseGoal();
        case 'resume':
          await chat.resumeGoal();
        case 'clear':
          await chat.clearGoal();
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('目标已更新')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('目标操作失败：$e')));
      }
    }
  }
}

class TodoHistoryPage extends StatelessWidget {
  const TodoHistoryPage({super.key, required this.entries});

  final List<TodoHistoryEntry> entries;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    final rows = [...entries]..sort((a, b) => b.seq.compareTo(a.seq));
    return Scaffold(
      body: SafeArea(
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
                  Text('待办历史', style: text.titleMedium),
                ],
              ),
            ),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Text(
                        '还没有待办记录',
                        style: text.bodySmall?.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final entry = rows[index];
                        final done = entry.todos
                            .where((t) => t.status == 'completed')
                            .length;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colors.codeWellBg,
                              borderRadius: BorderRadius.circular(AppShape.md),
                              border: Border.all(color: colors.codeWellBorder),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$done/${entry.todos.length} · ${entry.time.hour.toString().padLeft(2, '0')}:${entry.time.minute.toString().padLeft(2, '0')}',
                                  style: text.labelSmall?.copyWith(
                                    color: colors.textTertiary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                for (final todo in entry.todos)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 2,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          todo.status == 'completed'
                                              ? AppIcons.done
                                              : todo.status == 'in_progress'
                                              ? AppIcons.running
                                              : AppIcons.pending,
                                          size: 13,
                                          color: todo.status == 'completed'
                                              ? colors.success
                                              : todo.status == 'in_progress'
                                              ? Theme.of(context)
                                                    .colorScheme
                                                    .primary
                                              : colors.textDisabled,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            todo.content,
                                            style: text.bodySmall,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
