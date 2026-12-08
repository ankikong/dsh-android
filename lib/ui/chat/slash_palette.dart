import 'package:flutter/material.dart';

import '../../state/commands.dart';
import '../theme/theme.dart';

/// Dense "/" command menu above the composer, matching dsh-Go's flat rows.
class SlashPalette extends StatelessWidget {
  const SlashPalette({
    super.key,
    required this.commands,
    required this.token,
    required this.onPick,
  });

  final List<SlashCommandInfo> commands;
  final String token;
  final ValueChanged<SlashCommandInfo> onPick;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: GlassSurface(
        tier: GlassTier.sheet,
        borderRadius: AppShape.radiusXl,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 300),
          child: commands.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Text(
                    '没有匹配的命令',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: commands.length,
                  itemBuilder: (context, index) {
                    final command = commands[index];
                    final highlighted = token.isNotEmpty && index == 0;
                    return Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        onTap: () => onPick(command),
                        child: Container(
                          color: highlighted
                              ? colors.codeWellHeader.withValues(alpha: 0.55)
                              : null,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 24,
                                child: Icon(
                                  _iconFor(command.name),
                                  size: 18,
                                  color: colors.textTertiary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: command.label,
                                            style: textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurface,
                                                ),
                                          ),
                                          TextSpan(
                                            text:
                                                '  /${command.name}${command.hint == null ? '' : ' ${command.hint}'}',
                                            style: textTheme.labelSmall
                                                ?.copyWith(
                                                  color: colors.textTertiary,
                                                  fontFamily: 'monospace',
                                                ),
                                          ),
                                        ],
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (command.description.isNotEmpty)
                                      Text(
                                        command.description,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.labelSmall?.copyWith(
                                          color: colors.textDisabled,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (highlighted)
                                Icon(
                                  AppIcons.enterKey,
                                  size: 14,
                                  color: colors.textDisabled,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }

  static IconData _iconFor(String name) => switch (name) {
    'new' => AppIcons.add,
    'model' => AppIcons.model,
    'compact' => AppIcons.compact,
    'permission' => AppIcons.permissions,
    'plan' => AppIcons.plan,
    'goal' => AppIcons.goal,
    _ => AppIcons.command,
  };
}
