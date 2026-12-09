import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/agent_presets.dart';
import '../../state/sessions.dart';
import '../common/sheet_list.dart';
import '../theme/theme.dart';
import 'agent_preset_chip.dart';

/// 选择或查看 Agent 预设（模式）。会话开始后 Host 拒绝切换，弹层只解释原因。
Future<void> showAgentPresetSheet(
  BuildContext context,
  WidgetRef ref, {
  required String sessionId,
  required String? current,
  required bool locked,
}) async {
  final List<AgentPresetInfo> presets;
  try {
    presets = await ref.read(agentPresetProvider.future);
  } catch (e) {
    if (context.mounted) _toast(context, '读取模式失败：${_short(e)}');
    return;
  }
  if (!context.mounted) return;
  if (presets.isEmpty) {
    _toast(context, '主机没有可用模式。');
    return;
  }
  final picked = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) =>
        _AgentPresetSheet(presets: presets, current: current, locked: locked),
  );
  if (picked == null || !context.mounted) return;
  try {
    final committed = await ref
        .read(sessionsProvider.notifier)
        .selectAgentPreset(sessionId, picked);
    final preset = agentPresetById(presets, committed);
    if (context.mounted) {
      _toast(context, '已切换到「${agentPresetDisplayName(committed, preset)}」');
    }
  } catch (e) {
    if (!context.mounted) return;
    if (e is DshRemoteException && e.code == 'agent-preset/locked') {
      _toast(context, '对话已开始，模式不能修改；请新建会话后再选。');
    } else {
      _toast(context, '切换模式失败：${_short(e)}');
    }
  }
}

void _toast(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

String _short(Object error) {
  final text = error.toString();
  return text.length <= 160 ? text : '${text.substring(0, 160)}…';
}

class _AgentPresetSheet extends StatelessWidget {
  const _AgentPresetSheet({
    required this.presets,
    required this.current,
    required this.locked,
  });

  final List<AgentPresetInfo> presets;
  final String? current;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return ListSheet(
      title: '选择模式',
      trailing: Text(
        locked ? '已固定' : '开始前可切换',
        style: text.labelSmall?.copyWith(color: colors.textTertiary),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            locked
                ? '这个会话已经开始，模式在创建时确定。要换模式请新建会话。'
                : '模式决定这个会话能用的工具和工作方式；发出第一条消息后不能再改。',
            style: text.bodySmall?.copyWith(
              color: colors.textTertiary,
              height: 1.5,
            ),
          ),
        ),
        for (final preset in presets)
          _PresetRow(
            preset: preset,
            selected: preset.id == current,
            locked: locked,
            onTap: () => Navigator.of(context).pop(preset.id),
          ),
      ],
    );
  }
}

class _PresetRow extends StatelessWidget {
  const _PresetRow({
    required this.preset,
    required this.selected,
    required this.locked,
    required this.onTap,
  });

  final AgentPresetInfo preset;
  final bool selected;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    final broken = agentPresetBrokenReason(preset);
    final description = agentPresetDisplayDescription(preset);
    final enabled = !locked && broken == null;
    return ListTile(
      enabled: enabled,
      onTap: enabled ? onTap : null,
      leading: Icon(
        agentPresetIcon(preset.id),
        size: 20,
        color: enabled ? colors.textTertiary : colors.textDisabled,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              agentPresetDisplayName(preset.id, preset),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (preset.isDefault) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: colors.codeWellHeader.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '新任务默认',
                style: text.labelSmall?.copyWith(color: colors.textTertiary),
              ),
            ),
          ],
        ],
      ),
      subtitle: broken != null
          ? Text(
              '加载失败：$broken',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall?.copyWith(color: colors.danger),
            )
          : description == null
          ? null
          : Text(
              description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall?.copyWith(color: colors.textTertiary),
            ),
      trailing: selected
          ? Icon(AppIcons.selected, size: 18, color: colors.textTertiary)
          : null,
    );
  }
}
