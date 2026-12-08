import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../common/format.dart';
import '../theme/theme.dart';
import 'chat_entries.dart';

/// 最终回答下面的一行：步数、耗时、操作菜单（复制 / 选择文本复制）。
class TurnFooterMessageRow extends StatelessWidget {
  const TurnFooterMessageRow({super.key, required this.entry});

  final TurnFooterEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final trace = entry.trace;
    final duration = trace.duration;
    final parts = <String>[
      if (trace.steps > 0) '${trace.steps} 步',
      if (duration != null) formatDuration(duration),
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              parts.join(' · '),
              style: textTheme.labelSmall?.copyWith(
                color: colors.textTertiary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => _menu(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Icon(
                  AppIcons.more,
                  size: 16,
                  color: colors.textTertiary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _menu(BuildContext context) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(AppIcons.copy),
              title: const Text('复制回答'),
              enabled: entry.answerText.trim().isNotEmpty,
              onTap: () => Navigator.of(context).pop('copy'),
            ),
            ListTile(
              leading: const Icon(AppIcons.selectText),
              title: const Text('选择文本复制'),
              enabled: entry.answerText.trim().isNotEmpty,
              onTap: () => Navigator.of(context).pop('select'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    if (action == 'copy') {
      await Clipboard.setData(ClipboardData(text: entry.answerText));
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已复制回答')));
      }
      return;
    }
    if (action == 'select') {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('选择文本'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: SelectableText(entry.answerText),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: entry.answerText));
                if (context.mounted) Navigator.of(context).pop();
              },
              child: const Text('全选复制'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    }
  }
}
