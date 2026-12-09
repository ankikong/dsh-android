import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';

import '../common/format.dart';
import '../theme/theme.dart';

/// 一轮的交付文件卡：`present` 声明的文件，默认折叠成一行标题。
///
/// 展开后逐个列出文件名和说明（没有说明时回退到扩展名），点一行打开
/// App 内预览。不在卡里直接查文件，避免列表滚动时发起网络请求。
class DeliverablesCard extends StatefulWidget {
  const DeliverablesCard({
    super.key,
    required this.files,
    required this.onOpen,
  });

  final List<PresentedFile> files;
  final ValueChanged<PresentedFile> onOpen;

  @override
  State<DeliverablesCard> createState() => _DeliverablesCardState();
}

class _DeliverablesCardState extends State<DeliverablesCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final surfaces = DshSurfaces.of(context);
    final text = Theme.of(context).textTheme;
    final count = widget.files.length;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.xxs),
      child: GlassSurface(
        tier: GlassTier.card,
        borderRadius: AppShape.radiusLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: _expanded,
              label: '交付文件，$count 个文件，${_expanded ? '已展开' : '已折叠'}',
              child: ExcludeSemantics(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppShape.lg),
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                      child: Row(
                        children: [
                          Icon(
                            AppIcons.artifacts,
                            size: 18,
                            color: colors.textTertiary,
                          ),
                          const SizedBox(width: 8),
                          Text('交付文件', style: text.titleSmall),
                          const SizedBox(width: 8),
                          Text(
                            '$count 个文件',
                            style: text.labelSmall?.copyWith(
                              color: colors.textTertiary,
                            ),
                          ),
                          const Spacer(),
                          AnimatedRotation(
                            turns: _expanded ? 0.5 : 0,
                            duration: AppMotion.quick,
                            child: Icon(
                              AppIcons.expand,
                              size: 16,
                              color: colors.textDisabled,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            AnimatedSize(
              duration: AppMotion.collapse,
              curve: AppMotion.collapseCurve,
              alignment: Alignment.topCenter,
              child: _expanded
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(height: 0.5, color: surfaces.card.hairline),
                        for (final file in widget.files)
                          _PresentedFileRow(
                            file: file,
                            onTap: () => widget.onOpen(file),
                          ),
                        const SizedBox(height: AppSpace.xs),
                      ],
                    )
                  : const SizedBox(width: double.infinity, height: 0),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresentedFileRow extends StatelessWidget {
  const _PresentedFileRow({required this.file, required this.onTap});

  final PresentedFile file;
  final VoidCallback onTap;

  static String descriptionOf(PresentedFile file) {
    final trimmed = file.description
        ?.replaceAll(RegExp(r'\s*(?:\([^()]*\)|（[^（）]*）)\s*$'), '')
        .trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    final name = basenameOf(file.path);
    final dot = name.lastIndexOf('.');
    if (dot >= 0 && dot < name.length - 1) {
      return name.substring(dot + 1).toUpperCase();
    }
    return '文件';
  }

  static IconData _iconOf(String name) {
    final lower = name.toLowerCase();
    if (RegExp(r'\.(png|jpe?g|webp|gif|svg)$').hasMatch(lower)) {
      return AppIcons.image;
    }
    return AppIcons.document;
  }

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    final name = basenameOf(file.path);
    final shown = name.isEmpty ? '文件' : name;
    final description = descriptionOf(file);
    return Semantics(
      button: true,
      label: '预览 $shown，$description',
      child: ExcludeSemantics(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              child: Row(
                children: [
                  Icon(_iconOf(shown), size: 18, color: colors.textTertiary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          shown,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.labelSmall?.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    AppIcons.disclosure,
                    size: 15,
                    color: colors.textDisabled,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
