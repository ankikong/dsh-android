import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_info.dart';
import '../../state/hosts.dart';
import '../../state/notifications.dart';
import '../../state/settings.dart';
import '../common/backdrop.dart';
import '../common/glass_card.dart';
import '../hosts/host_pages.dart';
import 'about_page.dart';
import '../workspace/workspaces_page.dart';
import '../theme/theme.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final hostsState = ref.watch(hostsProvider);
    final notifications = ref.watch(notificationsProvider);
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
                    Text('设置', style: Theme.of(context).textTheme.titleMedium),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    ReadingColumn(
                      maxWidth: 720,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _SectionTitle('主机'),
                          GlassCard(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(
                              children: [
                                for (final host in orderedHosts(hostsState))
                                  ListTile(
                                    leading: Icon(
                                      host.id == hostsState.activeId
                                          ? AppIcons.selected
                                          : AppIcons.browser,
                                      color: host.id == hostsState.activeId
                                          ? Theme.of(context)
                                                .colorScheme
                                                .primary
                                          : null,
                                    ),
                                    title: Text(host.name),
                                    subtitle: Text(
                                      host.url,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: PopupMenuButton<String>(
                                      onSelected: (action) async {
                                        if (action == 'edit') {
                                          await Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  HostEditPage(host: host),
                                            ),
                                          );
                                        } else if (action == 'delete') {
                                          final ok = await _confirmRemove(
                                            context,
                                            host.name,
                                          );
                                          if (ok) {
                                            await ref
                                                .read(hostsProvider.notifier)
                                                .remove(host.id);
                                          }
                                        }
                                      },
                                      itemBuilder: (context) => const [
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Text('编辑'),
                                        ),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Text('删除'),
                                        ),
                                      ],
                                    ),
                                    onTap: () async {
                                      if (host.id == hostsState.activeId) {
                                        return;
                                      }
                                      await ref
                                          .read(hostsProvider.notifier)
                                          .select(host.id);
                                      if (context.mounted) {
                                        Navigator.of(context)
                                            .popUntil((route) => route.isFirst);
                                      }
                                    },
                                  ),
                                ListTile(
                                  leading: const Icon(AppIcons.add),
                                  title: const Text('添加主机'),
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const HostAddPage(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          _SectionTitle('工作区'),
                          GlassCard(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: ListTile(
                              leading: const Icon(AppIcons.folderOpen),
                              title: const Text('管理工作区'),
                              subtitle: const Text('新建会话时可绑定一个可复用目录'),
                              trailing: const Icon(
                                AppIcons.disclosure,
                                size: 16,
                              ),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const WorkspacesPage(),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          _SectionTitle('外观'),
                          GlassCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '主题',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium,
                                ),
                                const SizedBox(height: 8),
                                SegmentedButton<AppThemeMode>(
                                  segments: const [
                                    ButtonSegment(
                                      value: AppThemeMode.system,
                                      label: Text('跟随系统'),
                                    ),
                                    ButtonSegment(
                                      value: AppThemeMode.light,
                                      label: Text('浅色'),
                                    ),
                                    ButtonSegment(
                                      value: AppThemeMode.dark,
                                      label: Text('深色'),
                                    ),
                                  ],
                                  selected: {settings.themeMode},
                                  onSelectionChanged: (value) => ref
                                      .read(settingsProvider.notifier)
                                      .setThemeMode(value.first),
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  '配色',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium,
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: [
                                    for (final accent in AppAccent.presets)
                                      _AccentDot(
                                        accent: accent,
                                        selected:
                                            accent.id == settings.accentId,
                                        onTap: () => ref
                                            .read(settingsProvider.notifier)
                                            .setAccent(accent.id),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 20),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('玻璃模糊'),
                                  subtitle: const Text('关闭后使用不透明填充，省电、低端机更稳'),
                                  value: settings.glassBlur,
                                  onChanged: (value) => ref
                                      .read(settingsProvider.notifier)
                                      .setGlassBlur(value),
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('减少页面动画'),
                                  value: settings.instantPages,
                                  onChanged: (value) => ref
                                      .read(settingsProvider.notifier)
                                      .setInstantPages(value),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          _SectionTitle('通知'),
                          GlassCard(
                            child: Column(
                              children: [
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('允许通知'),
                                  subtitle: const Text('后台时提示失败、需要确认或需要回答'),
                                  value: notifications.enabled,
                                  onChanged: (value) async {
                                    final ok = await ref
                                        .read(notificationsProvider.notifier)
                                        .setEnabled(value);
                                    if (!ok && context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            const SnackBar(
                                              content: Text('通知权限未授予'),
                                            ),
                                          );
                                    }
                                  },
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('状态栏保活'),
                                  subtitle: const Text('常驻通知，保持远程连接；会增加耗电'),
                                  value: notifications.keepAlive,
                                  onChanged: notifications.enabled
                                      ? (value) => ref
                                            .read(
                                              notificationsProvider.notifier,
                                            )
                                            .setKeepAlive(value)
                                      : null,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          _SectionTitle('关于'),
                          GlassCard(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: ListTile(
                              leading: const Icon(AppIcons.info),
                              title: const Text('关于 DSH 远程'),
                              subtitle: Text('版本 $appVersion · 许可与第三方声明'),
                              trailing: const Icon(
                                AppIcons.disclosure,
                                size: 16,
                              ),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const AboutPage(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<bool> _confirmRemove(BuildContext context, String name) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('删除「$name」？'),
        content: const Text('保存的 token 和登录 cookie 会一起删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    return result == true;
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
    child: Text(
      text,
      style: AppType.eyebrow(color: DshColors.of(context).textTertiary),
    ),
  );
}

class _AccentDot extends StatelessWidget {
  const _AccentDot({
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final AppAccent accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: accent.seed,
                shape: BoxShape.circle,
                border: selected
                    ? Border.all(color: accent.seed, width: 2)
                    : null,
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: accent.seed.withValues(alpha: 0.4),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
              child: selected
                  ? Icon(
                      AppIcons.selected,
                      size: 16,
                      color: Theme.of(context).colorScheme.onPrimary,
                    )
                  : null,
            ),
            const SizedBox(height: 3),
            Text(
              accent.label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: selected ? colors.textTertiary : colors.textDisabled,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
