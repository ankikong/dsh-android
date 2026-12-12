import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// 过程行(思考、工具、工具组、整轮折叠)共用的单行头。
///
/// 只排图形列、标签、圆点分隔、单行细节、行尾状态与展开箭头；点按目标、
/// 颜色和展开内容由各行自己给。所有图形列与文字列的坐标都来自
/// [AppProcessRow]，这样换图标不会让标签一格一格地错开。
class ProcessRowHeader extends StatelessWidget {
  const ProcessRowHeader({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.labelColor,
    this.preview,
    this.previewStyle,
    this.status,
    this.statusColor,
    this.trailing = const <Widget>[],
    this.expanded = false,
    this.showChevron = true,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final Color labelColor;

  /// 标签后的单行细节；空串按没有处理，连圆点一起不画。
  final String? preview;
  final TextStyle? previewStyle;

  /// 行尾状态小字(运行中 / 完成 / 失败…)。
  final String? status;
  final Color? statusColor;

  /// 状态字之前的附加控件(例如工具行的「打开子代理」键)。
  final List<Widget> trailing;

  final bool expanded;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final detail = preview?.trim() ?? '';
    final hasDetail = detail.isNotEmpty;
    final labelStyle = textTheme.labelMedium?.copyWith(color: labelColor);
    return Row(
      children: [
        SizedBox(
          width: AppProcessRow.iconColumn,
          child: Icon(icon, size: AppProcessRow.icon, color: iconColor),
        ),
        const SizedBox(width: AppProcessRow.gap),
        if (hasDetail) ...[
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: labelStyle,
          ),
          const SizedBox(width: AppProcessRow.dotGap),
          _SeparatorDot(color: colors.textDisabled),
          const SizedBox(width: AppProcessRow.dotGap),
          Expanded(
            child: Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  previewStyle ??
                  textTheme.labelSmall?.copyWith(color: colors.textDisabled),
            ),
          ),
        ] else
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: labelStyle,
            ),
          ),
        ...trailing,
        if (status != null) ...[
          const SizedBox(width: AppProcessRow.trailingGap),
          Text(
            status!,
            maxLines: 1,
            style: textTheme.labelSmall?.copyWith(color: statusColor),
          ),
        ],
        if (showChevron) ...[
          const SizedBox(width: AppProcessRow.chevronGap),
          Icon(
            expanded ? AppIcons.collapse : AppIcons.expand,
            size: AppProcessRow.chevron,
            color: colors.textDisabled,
          ),
        ],
      ],
    );
  }
}

class _SeparatorDot extends StatelessWidget {
  const _SeparatorDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppProcessRow.dot,
      height: AppProcessRow.dot,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
