import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/notifications.dart';
import '../common/backdrop.dart';
import '../common/glass_card.dart';
import '../theme/theme.dart';
import 'settings_section.dart';

/// 通知二级页：总开关、提醒内容分类、提醒方式说明、测试提醒和保活。
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage>
    with WidgetsBindingObserver {
  /// null = 还没查过；查询失败按允许处理，避免误报。
  bool? _systemGranted;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshPermission();
  }

  Future<void> _refreshPermission() async {
    final granted = await ref
        .read(notificationsProvider.notifier)
        .checkPermission();
    if (!mounted) return;
    setState(() => _systemGranted = granted);
  }

  Future<void> _setEnabled(bool value) async {
    // 上一次「权限未授予」的提示可能在再次授权后还挂着，先收掉。
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final ok = await ref.read(notificationsProvider.notifier).setEnabled(value);
    if (!mounted) return;
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('通知权限未授予，请到系统设置里允许通知'),
          action: SnackBarAction(label: '去设置', onPressed: _openSystemSettings),
        ),
      );
    }
    await _refreshPermission();
  }

  Future<void> _openSystemSettings() async {
    final ok = await ref
        .read(notificationsProvider.notifier)
        .openSystemSettings();
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('没有找到系统通知设置页，请到系统设置里手动打开。')));
    }
  }

  Future<void> _sendTest() async {
    final sent = await ref
        .read(notificationsProvider.notifier)
        .sendTestNotification();
    if (!mounted || !sent) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('已发送测试提醒，可下拉通知栏查看。')));
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(notificationsProvider);
    final notifier = ref.read(notificationsProvider.notifier);
    final enabled = settings.enabled;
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
                    Text('通知', style: text.titleMedium),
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
                          GlassCard(
                            child: Column(
                              children: [
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('允许通知'),
                                  subtitle: const Text(
                                    '后台时提醒确认、回答和失败；关闭会同时停止状态栏保活',
                                  ),
                                  value: settings.enabled,
                                  onChanged: (value) => _setEnabled(value),
                                ),
                                if (enabled && _systemGranted == false)
                                  _PermissionNotice(
                                    onOpen: _openSystemSettings,
                                  ),
                              ],
                            ),
                          ),
                          const SettingsSectionTitle('提醒内容'),
                          GlassCard(
                            child: Column(
                              children: [
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('需要确认'),
                                  subtitle: const Text('工具调用等待你批准时'),
                                  value: settings.approvals,
                                  onChanged: enabled
                                      ? (value) => notifier.setApprovals(value)
                                      : null,
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('需要回答'),
                                  subtitle: const Text('DSH 向你提问时'),
                                  value: settings.questions,
                                  onChanged: enabled
                                      ? (value) => notifier.setQuestions(value)
                                      : null,
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('任务失败'),
                                  subtitle: const Text('会话报错时'),
                                  value: settings.errors,
                                  onChanged: enabled
                                      ? (value) => notifier.setErrors(value)
                                      : null,
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('任务结束'),
                                  subtitle: const Text('当前会话的一轮回复完成时'),
                                  value: settings.turnEnd,
                                  onChanged: enabled
                                      ? (value) => notifier.setTurnEnd(value)
                                      : null,
                                ),
                                if (enabled && !settings.hasAnyKind)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 4,
                                      bottom: 8,
                                    ),
                                    child: Text(
                                      '所有提醒内容都关闭时不会发送任何通知。',
                                      style: text.labelSmall?.copyWith(
                                        color: colors.textTertiary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SettingsSectionTitle('提醒方式'),
                          GlassCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '铃声、震动和通知重要性由系统通知设置控制。'
                                  '提醒默认响铃并震动，可在「系统通知设置」里单独调整。',
                                  style: text.bodySmall?.copyWith(
                                    color: colors.textTertiary,
                                    height: 1.5,
                                  ),
                                ),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                    onPressed: enabled ? _sendTest : null,
                                    icon: const Icon(
                                      AppIcons.notifications,
                                      size: 18,
                                    ),
                                    label: const Text('发送测试提醒'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SettingsSectionTitle('常驻通知'),
                          GlassCard(
                            child: SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('状态栏保活'),
                              subtitle: const Text(
                                '常驻通知保持远程连接；会增加耗电，不受铃声和震动影响',
                              ),
                              value: settings.keepAlive,
                              onChanged: enabled
                                  ? (value) => notifier.setKeepAlive(value)
                                  : null,
                            ),
                          ),
                          const SettingsSectionTitle('系统'),
                          GlassCard(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: ListTile(
                              leading: const Icon(AppIcons.configure),
                              title: const Text('系统通知设置'),
                              subtitle: const Text('选择铃声、通知重要性或关闭单个通道'),
                              trailing: const Icon(
                                AppIcons.disclosure,
                                size: 16,
                              ),
                              onTap: _openSystemSettings,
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
}

class _PermissionNotice extends StatelessWidget {
  const _PermissionNotice({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(AppIcons.warning, size: 16, color: colors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '系统通知已关闭',
                  style: text.bodySmall?.copyWith(color: colors.warning),
                ),
                const SizedBox(height: 2),
                Text(
                  '到系统设置里允许通知后才能收到提醒。',
                  style: text.labelSmall?.copyWith(color: colors.textTertiary),
                ),
              ],
            ),
          ),
          TextButton(onPressed: onOpen, child: const Text('去设置')),
        ],
      ),
    );
  }
}
