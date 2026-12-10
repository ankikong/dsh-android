import 'dart:math' as math;

import 'package:dsh_client/dsh_client.dart';

import 'package:flutter/material.dart';

import '../../state/usage.dart';
import '../common/format.dart';
import '../theme/theme.dart';

/// The composer's 15dp context ring + percentage.
class ContextRing extends StatelessWidget {
  const ContextRing({super.key, required this.usage, required this.onTap});

  final SessionUsage usage;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fraction = usage.contextFraction;
    if (fraction == null) return const SizedBox.shrink();
    final colors = DshColors.of(context);
    final tone = fraction >= 0.85
        ? colors.danger
        : fraction >= 0.6
        ? colors.warning
        : Theme.of(context).colorScheme.primary;
    return InkResponse(
      onTap: onTap,
      radius: 22,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: const Size.square(15),
              painter: _RingPainter(
                fraction: fraction,
                track: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.12),
                fill: tone,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              formatPercent(fraction),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: fraction >= 0.6 ? tone : colors.textTertiary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.fraction,
    required this.track,
    required this.fill,
  });

  final double fraction;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 2.2;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
    final sweep = math.max(fraction.clamp(0.0, 1.0), 0.02) * math.pi * 2;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, paint..color = fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.track != track || old.fill != fill;
}

Future<void> showUsageSheet(
  BuildContext context, {
  required SessionUsage usage,
  ModelSelection? model,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('用量', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            _UsageCard(usage: usage, model: model),
          ],
        ),
      ),
    ),
  );
}

class _UsageCard extends StatelessWidget {
  const _UsageCard({required this.usage, this.model});

  final SessionUsage usage;
  final ModelSelection? model;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final fraction = usage.contextFraction;
    final tokens = usage.contextTokens;
    final window = usage.contextWindow;
    final tone = fraction == null
        ? colors.textTertiary
        : fraction >= 0.85
        ? colors.danger
        : fraction >= 0.6
        ? colors.warning
        : Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.codeWellBg,
        borderRadius: BorderRadius.circular(AppShape.md),
        border: Border.all(color: colors.codeWellBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '上下文',
            style: textTheme.labelMedium?.copyWith(color: colors.textTertiary),
          ),
          const SizedBox(height: 8),
          if (fraction == null || tokens == null || window == null)
            Text(
              '等待 Host 提供上下文用量',
              style: textTheme.bodySmall?.copyWith(color: colors.textTertiary),
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatPercent(fraction),
                  style: textTheme.headlineMedium?.copyWith(
                    color: tone,
                    fontWeight: FontWeight.w500,
                    height: 1,
                  ),
                ),
                const Spacer(),
                Text(
                  '${formatTokens(tokens)} / ${formatTokens(window)}',
                  style: textTheme.labelMedium?.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 5,
                backgroundColor: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.08),
                valueColor: AlwaysStoppedAnimation(tone),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              [
                if ((usage.systemTokens ?? 0) > 0)
                  '系统 ${formatTokens(usage.systemTokens!)}',
                if ((usage.toolsTokens ?? 0) > 0)
                  '工具 ${formatTokens(usage.toolsTokens!)}',
                if ((usage.messageTokens ?? 0) > 0)
                  '消息 ${formatTokens(usage.messageTokens!)}',
              ].join(' · '),
              style: textTheme.labelSmall?.copyWith(color: colors.textTertiary),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            '本对话',
            style: textTheme.labelMedium?.copyWith(color: colors.textTertiary),
          ),
          const SizedBox(height: 6),
          _Line('输入', formatTokens(usage.input)),
          _Line('未缓存输入', formatTokens(usage.uncachedInput)),
          _Line('缓存读取', formatTokens(usage.cacheRead)),
          if (usage.cacheWrite > 0)
            _Line('缓存写入', formatTokens(usage.cacheWrite)),
          if (usage.cacheHitRate != null)
            _Line('缓存命中', formatPercent(usage.cacheHitRate!)),
          _Line('输出', formatTokens(usage.output)),
          if (usage.turns != null) _Line('轮次', '${usage.turns}'),
          if (usage.llmMs != null)
            _Line('模型耗时', formatDuration(Duration(milliseconds: usage.llmMs!))),
          if (usage.toolMs != null)
            _Line(
              '工具耗时',
              formatDuration(Duration(milliseconds: usage.toolMs!)),
            ),
          if (model != null) _Line('模型', '${model!.provider}/${model!.model}'),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(
            label,
            style: textTheme.bodySmall?.copyWith(color: colors.textTertiary),
          ),
          const Spacer(),
          Text(
            value,
            style: textTheme.bodySmall?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
