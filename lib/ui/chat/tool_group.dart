import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'message_rows.dart';

/// Collapsed summary for a run of tool calls, with active/awaiting calls kept
/// visible underneath (dsh-Go's ToolGroup).
class ToolGroupMessageRow extends StatefulWidget {
  const ToolGroupMessageRow({
    super.key,
    required this.tools,
    required this.sessionId,
    this.onOpenSubagent,
  });

  final List<ToolChatItem> tools;
  final String sessionId;
  final ValueChanged<String>? onOpenSubagent;

  @override
  State<ToolGroupMessageRow> createState() => _ToolGroupMessageRowState();
}

class _ToolGroupMessageRowState extends State<ToolGroupMessageRow> {
  bool _expanded = false;

  static bool _active(ToolChatItem tool) => switch (tool.status) {
    ToolStatus.streaming ||
    ToolStatus.running ||
    ToolStatus.awaitingApproval => true,
    _ => tool.pendingApproval != null,
  };

  static (String, Color) _status(List<ToolChatItem> tools, DshColors colors) {
    if (tools.any((t) => t.status == ToolStatus.awaitingApproval)) {
      return ('等待批准', colors.warning);
    }
    if (tools.any(
      (t) => t.status == ToolStatus.failed || t.status == ToolStatus.denied,
    )) {
      return ('有失败', colors.danger);
    }
    if (tools.any(_active)) return ('运行中', colors.info);
    return ('完成', colors.success);
  }

  static String _summary(List<ToolChatItem> tools) {
    var commands = 0;
    var files = 0;
    var edits = 0;
    var searches = 0;
    var other = 0;
    for (final tool in tools) {
      switch (tool.name) {
        case 'bash' || 'pwsh' || 'job_output' || 'job_list' || 'job_kill':
          commands++;
        case 'read' || 'read_image':
          files++;
        case 'write' || 'edit' || 'str_replace_editor':
          edits++;
        case 'grep' || 'glob':
          searches++;
        default:
          other++;
      }
    }
    final parts = <String>[
      if (commands > 0) '$commands 条命令',
      if (files > 0) '$files 个文件读取',
      if (edits > 0) '$edits 个文件修改',
      if (searches > 0) '$searches 次搜索',
      if (other > 0) '$other 个工具',
    ];
    return parts.isEmpty ? '${tools.length} 个工具调用' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final tools = widget.tools;
    final active = tools.where(_active).toList();
    final (statusText, statusColor) = _status(tools, colors);
    final showActive = !_expanded && active.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppShape.sm),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
                child: Row(
                  children: [
                    Icon(AppIcons.tool, size: 18, color: colors.textTertiary),
                    const SizedBox(width: 8),
                    Text(
                      '工具调用 · ${tools.length}',
                      style: textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _summary(tools),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                    ),
                    Text(
                      statusText,
                      style: textTheme.labelSmall?.copyWith(color: statusColor),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      _expanded ? AppIcons.collapse : AppIcons.expand,
                      size: 12,
                      color: colors.textDisabled,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (showActive)
            Padding(
              padding: const EdgeInsets.only(left: 14, top: 4),
              child: Column(
                children: [
                  for (final tool in active)
                    ToolMessageRow(
                      key: ValueKey(tool.key),
                      item: tool,
                      sessionId: widget.sessionId,
                    ),
                ],
              ),
            ),
          AnimatedSize(
            duration: AppMotion.quick,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Padding(
                    padding: const EdgeInsets.only(left: 14, top: 4),
                    child: Column(
                      children: [
                        for (final tool in tools)
                          ToolMessageRow(
                            key: ValueKey(tool.key),
                            item: tool,
                            sessionId: widget.sessionId,
                          ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity, height: 0),
          ),
        ],
      ),
    );
  }
}
