import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/hosts.dart';
import '../../state/sessions.dart';
import '../common/format.dart';
import '../hosts/connection_pages.dart';
import '../settings/settings_page.dart';
import '../workspace/workspaces_page.dart';
import '../theme/theme.dart';

/// Narrow-screen drawer: the pane plus the drawer's sheet glass.
class SessionsDrawer extends StatelessWidget {
  const SessionsDrawer({
    super.key,
    required this.onSessionSelected,
    required this.onNewSession,
  });

  final ValueChanged<String> onSessionSelected;
  final VoidCallback onNewSession;

  @override
  Widget build(BuildContext context) {
    final width = math.min(320.0, MediaQuery.sizeOf(context).width - 56);
    final surfaces = DshSurfaces.of(context);
    return Drawer(
      width: width,
      backgroundColor: Colors.transparent,
      child: surfaces.blurEnabled
          ? ClipRRect(
              borderRadius: const BorderRadius.horizontal(
                right: Radius.circular(AppShape.xl),
              ),
              child: BackdropFilter(
                filterConfig: ImageFilterConfig.blur(
                  sigmaX: 24,
                  sigmaY: 24,
                  bounded: true,
                ),
                child: SessionsPane(
                  onSessionSelected: onSessionSelected,
                  onNewSession: onNewSession,
                ),
              ),
            )
          : SessionsPane(
              onSessionSelected: onSessionSelected,
              onNewSession: onNewSession,
            ),
    );
  }
}

/// 会话目录。窄屏放在 [Drawer] 里；≥840dp 作为常驻侧栏（[embedded] = true）。
class SessionsPane extends ConsumerStatefulWidget {
  const SessionsPane({
    super.key,
    required this.onSessionSelected,
    required this.onNewSession,
    this.embedded = false,
  });

  final ValueChanged<String> onSessionSelected;
  final VoidCallback onNewSession;
  final bool embedded;

  @override
  ConsumerState<SessionsPane> createState() => _SessionsPaneState();
}

class _SessionsPaneState extends ConsumerState<SessionsPane> {
  final _search = TextEditingController();
  bool _showArchived = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _closeIfDrawer() {
    if (!widget.embedded) Navigator.of(context).pop();
  }

  Future<void> _pickDirectory() async {
    final sessions = ref.read(sessionsProvider).value ?? SessionsState.empty;
    final directories = sessionDirectories(sessions.all);
    final preference = ref.read(sessionDirectoryFilterProvider);
    final current = ref.read(activeSessionDirectoryFilterProvider);
    final selectedId = ref.read(selectedSessionProvider);
    final selected = selectedId == null ? null : sessions.byId(selectedId);
    final selectedDirectory = normalizeSessionCwd(selected?.cwd);
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final colors = DshColors.of(context);
        final text = Theme.of(context).textTheme;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Row(
                    children: [
                      Text('按目录筛选', style: text.titleMedium),
                      const Spacer(),
                      Text(
                        '${sessions.visible.length} 个会话',
                        style: text.labelSmall?.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                    children: [
                      if (selected != null)
                        ListTile(
                          enabled: selectedDirectory != null,
                          leading: const Icon(AppIcons.chat),
                          title: const Text('跟随当前会话'),
                          subtitle: Text(
                            selectedDirectory ?? '当前会话没有目录',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing:
                              preference.followSelected &&
                                  selectedDirectory != null
                              ? Icon(
                                  AppIcons.selected,
                                  size: 18,
                                  color: Theme.of(context).colorScheme.primary,
                                )
                              : null,
                          onTap: selectedDirectory == null
                              ? null
                              : () => Navigator.of(context).pop('__follow__'),
                        ),
                      ListTile(
                        leading: const Icon(AppIcons.chat),
                        title: const Text('全部目录'),
                        trailing: current == null
                            ? Icon(
                                AppIcons.selected,
                                size: 18,
                                color: Theme.of(context).colorScheme.primary,
                              )
                            : null,
                        onTap: () => Navigator.of(context).pop('__all__'),
                      ),
                      for (final directory in directories)
                        ListTile(
                          leading: const Icon(AppIcons.folderOpen),
                          title: Text(directory.label),
                          subtitle: Text(
                            directory.path,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${directory.count}',
                                style: text.labelSmall?.copyWith(
                                  color: colors.textTertiary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (!preference.followSelected &&
                                  current == directory.path)
                                Icon(
                                  AppIcons.selected,
                                  size: 18,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                            ],
                          ),
                          onTap: () =>
                              Navigator.of(context).pop(directory.path),
                        ),
                      const Divider(height: 12),
                      ListTile(
                        leading: const Icon(AppIcons.settings, size: 20),
                        title: const Text('管理工作区'),
                        onTap: () => Navigator.of(context).pop('__manage__'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (picked == null) return;
    if (!mounted) return;
    if (picked == '__manage__') {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const WorkspacesPage()));
      return;
    }
    final filter = ref.read(sessionDirectoryFilterProvider.notifier);
    if (picked == '__follow__') {
      filter.followCurrent();
    } else {
      filter.select(picked == '__all__' ? null : picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final host = ref.watch(activeHostProvider);
    final sessions = ref.watch(sessionsProvider).value ?? SessionsState.empty;
    final selected = ref.watch(selectedSessionProvider);
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    final surfaces = DshSurfaces.of(context);
    final query = _search.text.trim().toLowerCase();
    final filter = ref.watch(activeSessionDirectoryFilterProvider);
    final directories = sessionDirectories(sessions.all);
    final base = sessionsInDirectory(
      _showArchived ? sessions.archivedSessions : sessions.visible,
      filter,
    );
    final list = query.isEmpty
        ? base
        : [
            for (final s in base)
              if ((s.title ?? '').toLowerCase().contains(query)) s,
          ];

    return Container(
      decoration: BoxDecoration(
        color: surfaces.sheet.fallbackFill.withValues(
          alpha: widget.embedded ? 0.72 : 0.94,
        ),
        border: widget.embedded
            ? Border(right: BorderSide(color: surfaces.sheet.hairline))
            : null,
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 8, 8),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      AppIcons.command,
                      size: 20,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          host?.name ?? 'DSH',
                          style: text.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          host?.shortAddress ?? '',
                          style: text.labelSmall?.copyWith(
                            color: colors.textTertiary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '切换主机',
                    onPressed: () => showHostSwitcher(context, ref),
                    icon: const Icon(AppIcons.swap, size: 20),
                  ),
                ],
              ),
            ),
            if (directories.isNotEmpty || filter != null)
              _DirectoryFilterRow(
                label: filter == null ? '全部目录' : sessionDirectoryLabel(filter),
                count: base.length,
                onTap: _pickDirectory,
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: '搜索会话',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  prefixIcon: const Icon(AppIcons.search, size: 18),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () => setState(_search.clear),
                          icon: const Icon(AppIcons.close, size: 16),
                        ),
                ),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          query.isEmpty ? '还没有会话' : '没有匹配的会话',
                          style: text.bodySmall?.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                      itemCount: list.length,
                      itemBuilder: (context, index) {
                        final session = list[index];
                        return _SessionRow(
                          title:
                              session.title ??
                              (session.blank
                                  ? '新会话'
                                  : '会话 ${session.sessionId.substring(0, 6)}'),
                          subtitle: relativeTime(session.updatedAt),
                          running: session.running,
                          active: session.sessionId == selected,
                          onTap: () {
                            _closeIfDrawer();
                            widget.onSessionSelected(session.sessionId);
                          },
                        );
                      },
                    ),
            ),
            Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: () {
                        _closeIfDrawer();
                        widget.onNewSession();
                      },
                      icon: const Icon(AppIcons.add, size: 18),
                      label: const Text('新建会话'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: _showArchived ? '返回最近会话' : '已归档',
                    isSelected: _showArchived,
                    style: IconButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      backgroundColor: _showArchived
                          ? Theme.of(context).colorScheme.primaryContainer
                          : null,
                      foregroundColor: _showArchived
                          ? Theme.of(context).colorScheme.onPrimaryContainer
                          : null,
                    ),
                    onPressed: () =>
                        setState(() => _showArchived = !_showArchived),
                    icon: Icon(
                      _showArchived ? AppIcons.unarchive : AppIcons.archive,
                      size: 20,
                    ),
                  ),
                  IconButton(
                    tooltip: '设置',
                    style: IconButton.styleFrom(
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed: () {
                      _closeIfDrawer();
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SettingsPage(),
                        ),
                      );
                    },
                    icon: const Icon(AppIcons.settings, size: 20),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DirectoryFilterRow extends StatelessWidget {
  const _DirectoryFilterRow({
    required this.label,
    required this.count,
    required this.onTap,
  });

  final String label;
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 2),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppShape.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(
              children: [
                Icon(AppIcons.folderOpen, size: 16, color: colors.textTertiary),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall,
                  ),
                ),
                if (count != null) ...[
                  Text(
                    '$count',
                    style: text.labelSmall?.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Icon(AppIcons.expand, size: 16, color: colors.textTertiary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.title,
    required this.subtitle,
    required this.running,
    required this.active,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool running;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: active ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(AppShape.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppShape.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  child: running
                      ? Icon(AppIcons.running, size: 12, color: scheme.primary)
                      : null,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: active
                              ? scheme.onPrimaryContainer
                              : scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: text.labelSmall?.copyWith(
                          color: active
                              ? scheme.onPrimaryContainer.withValues(alpha: 0.7)
                              : colors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (active)
                  Icon(
                    AppIcons.selected,
                    size: 16,
                    color: scheme.onPrimaryContainer,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
