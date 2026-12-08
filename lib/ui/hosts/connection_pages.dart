import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../client/connection.dart';
import '../../state/connection.dart';
import '../../state/hosts.dart';
import '../common/backdrop.dart';
import '../common/glass_card.dart';
import '../theme/theme.dart';
import 'host_form.dart';
import 'host_pages.dart';
import '../settings/settings_page.dart';

class ConnectingPage extends ConsumerWidget {
  const ConnectingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = ref.watch(activeHostProvider);
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: DshBackdrop(
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 34,
                  height: 34,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const SizedBox(height: 22),
                Text('正在连接', style: text.titleMedium),
                const SizedBox(height: 8),
                Text(
                  host?.name ?? '',
                  style: text.bodySmall?.copyWith(color: colors.textTertiary),
                ),
                const SizedBox(height: 28),
                TextButton(
                  onPressed: () => showHostSwitcher(context, ref),
                  child: const Text('切换主机'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ConnectionErrorPage extends ConsumerStatefulWidget {
  const ConnectionErrorPage({super.key, required this.failure});

  final ConnectionFailure failure;

  @override
  ConsumerState<ConnectionErrorPage> createState() =>
      _ConnectionErrorPageState();
}

class _ConnectionErrorPageState extends ConsumerState<ConnectionErrorPage> {
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final host = ref.watch(activeHostProvider);
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: DshBackdrop(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
            child: ReadingColumn(
              maxWidth: 460,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: '返回',
                        onPressed: () => showHostSwitcher(context, ref),
                        icon: const Icon(AppIcons.back),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => setState(() => _editing = !_editing),
                        child: Text(_editing ? '收起' : '修改地址/token'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (!_editing) ...[
                    Icon(AppIcons.warning, size: 34, color: colors.danger),
                    const SizedBox(height: 18),
                    Text(widget.failure.message, style: text.headlineSmall),
                    if (host != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        '${host.name} · ${host.shortAddress}',
                        style: text.bodySmall?.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                    ],
                    if (widget.failure.hint != null) ...[
                      const SizedBox(height: 18),
                      GlassCard(
                        child: Text(
                          widget.failure.hint!,
                          style: text.bodyMedium?.copyWith(height: 1.6),
                        ),
                      ),
                    ],
                    if (widget.failure.detail != null) ...[
                      const SizedBox(height: 12),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: const EdgeInsets.only(bottom: 8),
                        title: Text('技术细节', style: text.labelMedium),
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: SelectableText(
                              widget.failure.detail!,
                              style: AppType.monoSmall(
                                color: colors.textTertiary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: () =>
                          ref.read(connectionProvider.notifier).retry(),
                      child: const Text('重试'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () => showHostSwitcher(context, ref),
                      child: const Text('切换主机'),
                    ),
                  ] else if (host != null)
                    GlassCard(
                      child: HostForm(
                        initialAddress: host.url,
                        initialName: host.name,
                        hostId: host.id,
                        submitLabel: '保存并重连',
                        onSubmit: (submission) async {
                          final changed =
                              submission.baseUri.toString() != host.url;
                          final updated = host.copyWith(
                            name: submission.name ?? host.name,
                            url: submission.address,
                          );
                          await ref
                              .read(hostsProvider.notifier)
                              .update(
                                updated,
                                token: submission.token,
                                headers: submission.headers,
                                addressChanged: changed,
                              );
                          if (!changed) {
                            ref.read(connectionProvider.notifier).retry();
                          }
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 主机切换/选择底部弹层。没有主机时什么都不做（RootGate 会落到欢迎页）。
Future<void> showHostSwitcher(BuildContext context, WidgetRef ref) async {
  final hosts = ref.read(hostsProvider);
  if (hosts.hosts.isEmpty) return;
  final selected = await showModalBottomSheet<String>(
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
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  Text('切换主机', style: text.titleMedium),
                  const Spacer(),
                  Text(
                    '${hosts.hosts.length} 台',
                    style: text.labelSmall?.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            for (final host in orderedHosts(hosts))
              ListTile(
                leading: Icon(
                  host.id == hosts.activeId
                      ? AppIcons.selected
                      : AppIcons.browser,
                ),
                title: Text(host.name),
                subtitle: Text(
                  host.shortAddress,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.of(context).pop(host.id),
              ),
            ListTile(
              leading: const Icon(AppIcons.add),
              title: const Text('添加主机'),
              onTap: () => Navigator.of(context).pop('__add__'),
            ),
            ListTile(
              leading: const Icon(AppIcons.settings),
              title: const Text('管理主机'),
              onTap: () => Navigator.of(context).pop('__settings__'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
  if (selected == null || !context.mounted) return;
  if (selected == '__settings__') {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsPage()));
    return;
  }
  if (selected == '__add__') {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const HostAddPage()));
    return;
  }
  await ref.read(hostsProvider.notifier).select(selected);
}
