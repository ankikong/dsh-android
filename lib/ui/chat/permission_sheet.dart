import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/chat.dart';
import '../../state/connection.dart';
import '../theme/theme.dart';

const permissionPresetNames = <String, String>{
  'read-only': '只读',
  'workspace-write': '工作区修改',
  'workspace-write-no-approval': '工作区修改（免审批）',
  'read-only-no-approval': '只读（免审批）',
  'danger-full-access': '完全权限',
  'auto': '自动',
  'custom': '自定义',
};

const permissionPresetDescriptions = <String, String>{
  'read-only': '只能读取工作区，不能修改',
  'workspace-write': '可修改工作区；超出范围需审批',
  'workspace-write-no-approval': '可修改工作区，超出范围也不询问',
  'read-only-no-approval': '只读，但不再弹出审批',
  'danger-full-access': '不受工作区限制，可执行任意命令',
  'auto': '由 Host 自动选择',
  'custom': 'Host 定义的权限组合',
};

String permissionPresetName(String? preset) =>
    permissionPresetNames[preset] ?? preset ?? '权限';

bool permissionIsRisky(String? preset) =>
    preset == 'danger-full-access' || preset == 'auto';

/// Compact current-permission chip above/inside the composer.
class PermissionChip extends StatelessWidget {
  const PermissionChip({super.key, required this.preset, required this.onTap});

  final String? preset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final risky = permissionIsRisky(preset);
    final fg = risky ? colors.onWarningContainer : colors.textTertiary;
    return Material(
      color: risky
          ? colors.warningContainer.withValues(alpha: 0.85)
          : Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(
          color: risky
              ? colors.warning.withValues(alpha: 0.35)
              : colors.codeWellBorder,
          width: 0.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                risky ? AppIcons.permissionRisky : AppIcons.permissions,
                size: 13,
                color: fg,
              ),
              const SizedBox(width: 4),
              Text(
                permissionPresetName(preset),
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: fg),
              ),
              Icon(AppIcons.disclosure, size: 11, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showPermissionSheet(
  BuildContext context,
  WidgetRef ref, {
  required String sessionId,
  required String? current,
}) async {
  final client = ref.read(connectionProvider).value?.client;
  var options = const <({String value, String name, String? description})>[];
  if (client != null) {
    try {
      options = (await client.permissionPresets()).options;
    } catch (_) {
      // Fall back to the known presets below.
    }
  }
  if (options.isEmpty) {
    options = [
      (value: 'read-only', name: '只读', description: '只能读取文件，不能修改'),
      (value: 'workspace-write', name: '工作区修改', description: '允许修改当前工作区'),
      (
        value: 'danger-full-access',
        name: '完全权限',
        description: '不受工作区限制，可执行任意命令',
      ),
    ];
  }
  if (!context.mounted) return;
  final picked = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final colors = DshColors.of(context);
      final text = Theme.of(context).textTheme;
      return SafeArea(
        top: false,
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
                child: Text('权限', style: text.titleMedium),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                  children: [
                    for (final option in options)
                      ListTile(
                        leading: Icon(
                          permissionIsRisky(option.value)
                              ? AppIcons.permissionRisky
                              : AppIcons.permissions,
                          color: permissionIsRisky(option.value)
                              ? colors.warning
                              : null,
                        ),
                        title: Text(option.name),
                        subtitle: option.description == null
                            ? null
                            : Text(option.description!),
                        trailing: current == option.value
                            ? Icon(
                                AppIcons.selected,
                                color: Theme.of(context).colorScheme.primary,
                              )
                            : null,
                        onTap: () => Navigator.of(context).pop(option.value),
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
  if (picked == null || picked == current || !context.mounted) return;
  try {
    await ref
        .read(chatProvider(sessionId).notifier)
        .setPermissionPreset(picked);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('权限已切换为 ${permissionPresetName(picked)}')),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('切换权限失败：$e')));
  }
}
