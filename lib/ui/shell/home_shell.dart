import 'package:dsh_client/dsh_client.dart' show SessionSummary;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/hosts.dart';
import '../../state/sessions.dart';
import '../common/backdrop.dart';
import '../hosts/connection_pages.dart';
import '../session/session_actions.dart';
import '../chat/chat_page.dart';
import '../chat/subagent_tree.dart';
import 'notification_watcher.dart';
import '../../state/chat.dart';
import '../theme/theme.dart';
import 'sessions_drawer.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  final _scaffold = GlobalKey<ScaffoldState>();
  bool _creating = false;
  bool _sidebarOpen = true;

  Future<void> _newSession() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_creating) return;
    final workspaces = ref.read(sessionsProvider).value?.workspaces ?? const [];
    String? workspaceId;
    if (workspaces.isNotEmpty && mounted) {
      final picked = await showModalBottomSheet<String>(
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
                  child: Row(
                    children: [
                      Text('新建会话', style: text.titleMedium),
                      const Spacer(),
                      Text(
                        '选择工作区',
                        style: text.labelSmall?.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                ListTile(
                  leading: const Icon(AppIcons.chat),
                  title: const Text('空白会话'),
                  subtitle: const Text('不绑定工作区'),
                  onTap: () => Navigator.of(context).pop('__blank__'),
                ),
                for (final ws in workspaces)
                  ListTile(
                    leading: const Icon(AppIcons.folderOpen),
                    title: Text(ws.title.isEmpty ? ws.path : ws.title),
                    subtitle: Text(
                      ws.path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.of(context).pop(ws.workspaceId),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      );
      if (picked == null || !mounted) return;
      workspaceId = picked == '__blank__' ? null : picked;
    }
    setState(() => _creating = true);
    try {
      final created = await ref
          .read(sessionsProvider.notifier)
          .create(workspaceId: workspaceId);
      ref.read(selectedSessionProvider.notifier).select(created.sessionId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('新建会话失败：$e')));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  void _select(String id) =>
      ref.read(selectedSessionProvider.notifier).select(id);

  @override
  Widget build(BuildContext context) {
    final host = ref.watch(activeHostProvider);
    final selectedId = ref.watch(selectedSessionProvider);
    final sessions = ref.watch(sessionsProvider);
    final selected = selectedId == null
        ? null
        : sessions.value?.byId(selectedId);
    final followTitle = selectedId == null
        ? null
        : ref.watch(chatProvider(selectedId).select((s) => s.title));
    final isSubagent = selected?.isSubagent == true;
    final sessionsValue = sessions.value;
    final subagentRoot = selectedId == null || sessionsValue == null
        ? null
        : subagentRootId(sessionsValue, selectedId);
    final showSubagents =
        subagentRoot != null &&
        sessionsValue != null &&
        hasSubagentTree(sessionsValue, selectedId!);

    final content = Column(
      children: [
        if (selectedId != null)
          NotificationWatcher(
            key: ValueKey('notify-$selectedId'),
            sessionId: selectedId,
          ),
        _Header(
          title: isSubagent
              ? '子代理 · ${followTitle ?? selected?.title ?? '会话'}'
              : followTitle ?? selected?.title ?? host?.name ?? 'DSH',
          hostName: host?.shortAddress ?? '',
          leadingIcon: isSubagent ? AppIcons.back : AppIcons.menu,
          leadingTooltip: isSubagent ? '返回主会话' : '会话',
          onMenu: () {
            FocusManager.instance.primaryFocus?.unfocus();
            if (isSubagent) {
              final parent = selected?.parentSessionId;
              if (parent == null || parent.isEmpty) {
                ref.read(selectedSessionProvider.notifier).clear();
              } else {
                _select(parent);
              }
              return;
            }
            if (MediaQuery.sizeOf(context).width >= 840) {
              setState(() => _sidebarOpen = !_sidebarOpen);
            } else {
              _scaffold.currentState?.openDrawer();
            }
          },
          onHost: () {
            FocusManager.instance.primaryFocus?.unfocus();
            showHostSwitcher(context, ref);
          },
          onNew: _creating ? null : _newSession,
          onMore: selectedId == null
              ? null
              : () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  showSessionActions(context, ref, selectedId);
                },
          onSubagents: showSubagents
              ? () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  showSubagentTree(
                    context,
                    ref,
                    sessionId: selectedId,
                    onOpen: _select,
                  );
                }
              : null,
        ),
        Expanded(
          child: sessions.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => _LoadError(
              error: e,
              onRetry: () => ref.read(sessionsProvider.notifier).refresh(),
            ),
            data: (value) => selected == null
                ? _EmptySession(onNew: _newSession, sessions: value)
                : ChatPage(
                    key: ValueKey(selected.sessionId),
                    sessionId: selected.sessionId,
                  ),
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 840;
        return Scaffold(
          key: _scaffold,
          drawer: wide
              ? null
              : SessionsDrawer(
                  onSessionSelected: _select,
                  onNewSession: _newSession,
                ),
          body: DshBackdrop(
            child: SafeArea(
              bottom: false,
              child: wide
                  ? Row(
                      children: [
                        if (_sidebarOpen)
                          SizedBox(
                            width: 320,
                            child: SessionsPane(
                              embedded: true,
                              onSessionSelected: _select,
                              onNewSession: _newSession,
                            ),
                          ),
                        Expanded(child: content),
                      ],
                    )
                  : content,
            ),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.hostName,
    required this.onMenu,
    required this.onHost,
    required this.onNew,
    required this.onMore,
    this.onSubagents,
    this.leadingIcon = AppIcons.menu,
    this.leadingTooltip = '会话',
  });

  final String title;
  final String hostName;
  final IconData leadingIcon;
  final String leadingTooltip;
  final VoidCallback onMenu;
  final VoidCallback onHost;
  final VoidCallback? onNew;
  final VoidCallback? onMore;
  final VoidCallback? onSubagents;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = DshColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: GlassSurface(
        tier: GlassTier.chrome,
        borderRadius: AppShape.radiusXl,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: [
            IconButton(
              tooltip: leadingTooltip,
              onPressed: onMenu,
              icon: Icon(leadingIcon),
            ),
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
                  GestureDetector(
                    onTap: onHost,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          hostName,
                          style: text.labelSmall?.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          AppIcons.dropdown,
                          size: 12,
                          color: colors.textTertiary,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (onSubagents != null)
              IconButton(
                tooltip: '子代理',
                onPressed: onSubagents,
                icon: const Icon(AppIcons.subagents),
              ),
            if (onMore != null)
              IconButton(
                tooltip: '会话操作',
                onPressed: onMore,
                icon: const Icon(AppIcons.more),
              ),
            IconButton(
              tooltip: '新建会话',
              onPressed: onNew,
              icon: const Icon(AppIcons.add),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptySession extends StatelessWidget {
  const _EmptySession({required this.onNew, required this.sessions});

  final VoidCallback onNew;
  final SessionsState sessions;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    final recent = sessions.visible.take(3).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 48, 20, 32),
      children: [
        ReadingColumn(
          maxWidth: 520,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('已经连上远程 DSH', style: AppType.display(size: 28)),
              const SizedBox(height: 10),
              Text(
                '会话、工具调用和工作区都在你的主机上运行；这里只负责显示与交互。',
                style: text.bodyMedium?.copyWith(
                  color: colors.textTertiary,
                  height: 1.65,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onNew,
                icon: const Icon(AppIcons.add, size: 18),
                label: const Text('新建会话'),
              ),
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 36),
                Text(
                  '最近会话',
                  style: AppType.eyebrow(color: colors.textTertiary),
                ),
                const SizedBox(height: 8),
                for (final s in recent) _RecentRow(session: s),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RecentRow extends ConsumerWidget {
  const _RecentRow({required this.session});

  final SessionSummary session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GlassSurface(
        tier: GlassTier.card,
        borderRadius: AppShape.radiusLg,
        onTap: () => ref
            .read(selectedSessionProvider.notifier)
            .select(session.sessionId),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(AppIcons.chat, size: 18, color: colors.textTertiary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                session.title ?? '新会话',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium,
              ),
            ),
            Icon(AppIcons.disclosure, size: 16, color: colors.textDisabled),
          ],
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppIcons.warning, size: 30, color: colors.danger),
            const SizedBox(height: 14),
            Text('读取会话失败', style: text.titleMedium),
            const SizedBox(height: 6),
            SelectableText(
              '$error',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: colors.textTertiary),
            ),
            const SizedBox(height: 18),
            OutlinedButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
    );
  }
}
