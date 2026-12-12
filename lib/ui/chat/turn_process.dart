import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'chat_entries.dart';
import 'process_row.dart';

/// Collapsed process for one normally completed turn (dsh-Go's TurnProcessRow).
class TurnProcessMessageRow extends StatefulWidget {
  const TurnProcessMessageRow({
    super.key,
    required this.entry,
    required this.builder,
  });

  final TurnProcessEntry entry;

  /// Renders one child entry (ChatItemEntry / ToolGroupEntry).
  final Widget Function(ChatEntry entry) builder;

  @override
  State<TurnProcessMessageRow> createState() => _TurnProcessMessageRowState();
}

class _TurnProcessMessageRowState extends State<TurnProcessMessageRow> {
  bool _expanded = false;

  String get _label {
    final entry = widget.entry;
    final parts = <String>[
      '已完成',
      if (entry.toolCalls > 0) '${entry.toolCalls} 次工具调用',
      if (entry.messages > 0) '${entry.messages} 条消息',
      if (entry.toolCalls == 0 && entry.messages == 0 && entry.thoughts > 0)
        '${entry.thoughts} 段思考',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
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
                padding: AppProcessRow.padding,
                child: ProcessRowHeader(
                  icon: AppIcons.completed,
                  iconColor: colors.textTertiary,
                  label: _label,
                  labelColor: colors.textTertiary,
                  expanded: _expanded,
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: AppMotion.quick,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Padding(
                    padding: const EdgeInsets.only(
                      left: AppProcessRow.lineInset,
                      top: 3,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: colors.codeWellBorder,
                            width: AppProcessRow.hairline,
                          ),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left:
                              AppProcessRow.textInset -
                              AppProcessRow.lineInset -
                              AppProcessRow.hairline,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final entry in widget.entry.process)
                              widget.builder(entry),
                          ],
                        ),
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity, height: 0),
          ),
        ],
      ),
    );
  }
}
