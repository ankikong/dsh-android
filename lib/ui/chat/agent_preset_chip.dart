import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/agent_presets.dart';
import '../theme/theme.dart';
import 'agent_preset_sheet.dart';

/// 内置模式各自的图标；自定义模式沿用标准模式的预设图标。
IconData agentPresetIcon(String? id) => switch (id) {
  'ptc' => AppIcons.presetPtc,
  'minimal' => AppIcons.presetMinimal,
  'cordis' => AppIcons.presetCordis,
  _ => AppIcons.presetStandard,
};

/// 会话模式的胶囊。空白会话可点开切换；开始后只读，点击会说明原因。
class AgentPresetChip extends ConsumerWidget {
  const AgentPresetChip({
    super.key,
    required this.sessionId,
    required this.presetId,
    required this.locked,
  });

  final String sessionId;
  final String? presetId;
  final bool locked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presets = ref.watch(agentPresetProvider).value;
    final effectiveId =
        presetId ?? (presets == null ? null : defaultAgentPresetId(presets));
    final preset = presets == null
        ? null
        : agentPresetById(presets, effectiveId);
    final name = agentPresetDisplayName(effectiveId, preset);
    final colors = DshColors.of(context);
    final foreground = locked ? colors.textDisabled : colors.textTertiary;
    return Material(
      color: Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(color: colors.codeWellBorder, width: 0.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showAgentPresetSheet(
          context,
          ref,
          sessionId: sessionId,
          current: effectiveId,
          locked: locked,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(agentPresetIcon(effectiveId), size: 13, color: foreground),
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: foreground),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                locked ? AppIcons.lock : AppIcons.dropdown,
                size: 11,
                color: foreground,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
