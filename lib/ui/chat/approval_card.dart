import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/chat.dart';
import '../common/glass_card.dart';
import '../theme/theme.dart';

class ApprovalCard extends ConsumerStatefulWidget {
  const ApprovalCard({
    super.key,
    required this.sessionId,
    required this.request,
  });

  final String sessionId;
  final ApprovalRequest request;

  @override
  ConsumerState<ApprovalCard> createState() => _ApprovalCardState();
}

class _ApprovalCardState extends ConsumerState<ApprovalCard> {
  bool _busy = false;

  Future<void> _decide(ApprovalDecision decision) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(chatProvider(widget.sessionId).notifier)
          .respondApproval(widget.request, decision);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('应答失败：$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    final reason =
        widget.request.displayReason['zh'] ??
        widget.request.displayReason['zh-CN'] ??
        widget.request.reason ??
        widget.request.describe('zh');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(AppIcons.approval, size: 18, color: colors.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '需要你的批准',
                    style: text.titleSmall?.copyWith(color: colors.warning),
                  ),
                ),
                Text(
                  widget.request.toolName,
                  style: AppType.monoLabel(color: colors.textTertiary),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SelectableText(
              reason,
              style: text.bodyMedium?.copyWith(height: 1.55),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _decide(ApprovalDecision.allowOnce),
                    child: const Text('允许一次'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _decide(ApprovalDecision.reject),
                  child: const Text('拒绝'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _busy ? null : () => _decide(ApprovalDecision.pass),
              child: const Text('交给其他客户端'),
            ),
          ],
        ),
      ),
    );
  }
}
