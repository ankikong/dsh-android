import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/chat.dart';
import '../../state/models.dart';
import '../theme/theme.dart';

Future<void> showModelSheet(
  BuildContext context,
  WidgetRef ref,
  String sessionId,
  ModelSelection? current,
) async {
  final ModelCatalog catalog;
  try {
    catalog = await ref.read(modelCatalogProvider.future);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('读取模型目录失败：$e')));
    }
    return;
  }
  if (!context.mounted) return;
  if (catalog.groups.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('主机没有可用模型。先在主机上配置 provider key。')),
    );
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _ModelSheet(
      catalog: catalog,
      current: current,
      onPick: (model, effort) async {
        try {
          await ref
              .read(chatProvider(sessionId).notifier)
              .selectModel(
                provider: model.provider,
                model: model.id,
                reasoningEffort: effort,
              );
          if (context.mounted) Navigator.of(context).pop();
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text('切换模型失败：$e')));
          }
        }
      },
    ),
  );
}

class _ModelSheet extends StatelessWidget {
  const _ModelSheet({
    required this.catalog,
    required this.current,
    required this.onPick,
  });

  final ModelCatalog catalog;
  final ModelSelection? current;
  final Future<void> Function(ModelInfo model, String? effort) onPick;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  Text('选择模型', style: text.titleMedium),
                  const Spacer(),
                  if (current != null)
                    Text(
                      '${current!.provider}/${current!.model}',
                      style: text.labelSmall?.copyWith(
                        color: colors.textTertiary,
                      ),
                    ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                children: [
                  for (final group in catalog.groups) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                      child: Text(
                        group.name,
                        style: AppType.eyebrow(color: colors.textTertiary),
                      ),
                    ),
                    for (final model in group.models)
                      _ModelRow(
                        model: model,
                        selected:
                            current?.provider == model.provider &&
                            current?.model == model.id,
                        onTap: () => _choose(context, model),
                      ),
                  ],
                  if (catalog.failures.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    for (final failure in catalog.failures)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          '${failure.name}：${failure.message}',
                          style: text.labelSmall?.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _choose(BuildContext context, ModelInfo model) async {
    final efforts = model.efforts;
    if (efforts.isEmpty) {
      await onPick(model, null);
      return;
    }
    final effort = await showModalBottomSheet<String?>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final colors = DshColors.of(context);
        final text = Theme.of(context).textTheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [
                    Text('推理强度', style: text.titleMedium),
                    const Spacer(),
                    Text(
                      model.name,
                      style: text.labelSmall?.copyWith(
                        color: colors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              ListTile(
                title: const Text('默认'),
                subtitle: const Text('由主机决定'),
                onTap: () => Navigator.of(context).pop(''),
              ),
              for (final e in efforts)
                ListTile(
                  title: Text(e.name),
                  subtitle: e.description == null ? null : Text(e.description!),
                  selected: current?.reasoningEffort == e.id,
                  trailing: current?.reasoningEffort == e.id
                      ? const Icon(AppIcons.selected, size: 18)
                      : null,
                  onTap: () => Navigator.of(context).pop(e.id),
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (effort == null) return;
    await onPick(model, effort.isEmpty ? null : effort);
  }
}

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    required this.model,
    required this.selected,
    required this.onTap,
  });

  final ModelInfo model;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppShape.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(model.name, style: text.bodyMedium),
                    if (model.description != null &&
                        model.description!.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        model.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelSmall?.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                    ],
                    if (model.efforts.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        '推理强度：${model.efforts.map((e) => e.name).join(' / ')}',
                        style: text.labelSmall?.copyWith(
                          color: colors.textDisabled,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (selected)
                Icon(
                  AppIcons.selected,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
