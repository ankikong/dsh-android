import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/chat.dart';
import '../common/glass_card.dart';
import '../theme/theme.dart';

class QuestionCard extends ConsumerStatefulWidget {
  const QuestionCard({
    super.key,
    required this.sessionId,
    required this.request,
  });

  final String sessionId;
  final UserQuestionRequest request;

  @override
  ConsumerState<QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends ConsumerState<QuestionCard> {
  final _selected = <String, Set<String>>{};
  final _custom = <String, TextEditingController>{};
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _custom.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _customFor(String id) =>
      _custom.putIfAbsent(id, TextEditingController.new);

  void _toggle(UserQuestion q, String label) {
    setState(() {
      final set = _selected.putIfAbsent(q.id, () => <String>{});
      if (q.multiSelect) {
        if (!set.add(label)) set.remove(label);
      } else {
        set
          ..clear()
          ..add(label);
      }
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final answers = <QuestionAnswer>[];
    for (final q in widget.request.questions) {
      final selected = _selected[q.id] ?? const <String>{};
      final custom = _custom[q.id]?.text.trim();
      if (selected.isEmpty && (custom == null || custom.isEmpty)) {
        setState(() => _error = '请先回答：${q.header ?? q.question}');
        return;
      }
      answers.add(
        QuestionAnswer(
          q.id,
          selected: selected.toList(),
          custom: custom?.isEmpty == true ? null : custom,
        ),
      );
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(chatProvider(widget.sessionId).notifier)
          .answerQuestion(widget.request, answers);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '提交失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(chatProvider(widget.sessionId).notifier)
          .rejectQuestion(widget.request);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '拒绝失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  AppIcons.question,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('DSH 想问你', style: text.titleSmall)),
              ],
            ),
            for (final q in widget.request.questions) ...[
              const SizedBox(height: 14),
              if (q.header != null && q.header!.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    q.header!,
                    style: AppType.eyebrow(color: colors.textTertiary),
                  ),
                ),
              SelectableText(
                q.question,
                style: text.bodyMedium?.copyWith(height: 1.55),
              ),
              if (q.detail != null && q.detail!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                SelectableText(
                  q.detail!,
                  style: text.bodySmall?.copyWith(color: colors.textTertiary),
                ),
              ],
              const SizedBox(height: 10),
              for (final option in q.options)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _OptionRow(
                    label: option.label,
                    description: option.description,
                    selected: (_selected[q.id] ?? const <String>{}).contains(
                      option.label,
                    ),
                    multi: q.multiSelect,
                    onTap: _busy ? null : () => _toggle(q, option.label),
                  ),
                ),
              TextField(
                controller: _customFor(q.id),
                enabled: !_busy,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(hintText: '其他答案（可选）'),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: text.bodySmall?.copyWith(color: colors.danger),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: const Text('提交回答'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _busy ? null : _reject,
                  child: const Text('拒绝'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.description,
    required this.selected,
    required this.multi,
    required this.onTap,
  });

  final String label;
  final String? description;
  final bool selected;
  final bool multi;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Material(
      color: selected ? scheme.primaryContainer : colors.codeWellBg,
      borderRadius: BorderRadius.circular(AppShape.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppShape.sm),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected
                    ? (multi ? AppIcons.checkboxOn : AppIcons.radioOn)
                    : (multi ? AppIcons.checkboxOff : AppIcons.radioOff),
                size: 18,
                color: selected
                    ? scheme.onPrimaryContainer
                    : colors.textTertiary,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: text.bodyMedium?.copyWith(
                        color: selected
                            ? scheme.onPrimaryContainer
                            : scheme.onSurface,
                      ),
                    ),
                    if (description != null &&
                        description!.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        description!,
                        style: text.labelSmall?.copyWith(
                          color: selected
                              ? scheme.onPrimaryContainer.withValues(
                                  alpha: 0.75,
                                )
                              : colors.textTertiary,
                        ),
                      ),
                    ],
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
