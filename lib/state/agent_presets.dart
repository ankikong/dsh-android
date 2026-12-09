import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection.dart';

/// 主机上可选的 Agent 预设（即“模式”）。
///
/// `agentPresets/list` 对内置预设只给 id，名称/说明由客户端补齐；自定义预设
/// 才带 Host 提供的 name/description。读取失败由调用方的错误态处理，不要在
/// 这里伪造列表。
final agentPresetProvider = FutureProvider.autoDispose<List<AgentPresetInfo>>((
  ref,
) async {
  final conn = ref.watch(connectionProvider).value;
  if (conn == null) throw StateError('未连接主机');
  return conn.client.listAgentPresets();
});

const builtinAgentPresetNames = <String, String>{
  'standard': '标准模式',
  'ptc': 'PTC 模式',
  'minimal': '极简模式',
  'cordis': '创造模式',
};

const builtinAgentPresetDescriptions = <String, String>{
  'standard': '直接调用工具处理代码、文件和资料，适合大多数任务',
  'ptc': '用代码批量调用工具，再筛选、整理或汇总结果',
  'minimal': '只用终端和图片读取，适合对比基础表现',
  'cordis': '用对话定制 DSH，添加插件或创建新模式',
};

AgentPresetInfo? agentPresetById(List<AgentPresetInfo> presets, String? id) {
  if (id == null) return null;
  for (final preset in presets) {
    if (preset.id == id) return preset;
  }
  return null;
}

/// Host 标记的新任务默认预设。不可用或没标记时返回 null。
String? defaultAgentPresetId(List<AgentPresetInfo> presets) {
  for (final preset in presets) {
    if (preset.isDefault && preset.broken == null) return preset.id;
  }
  for (final preset in presets) {
    if (preset.broken == null) return preset.id;
  }
  return null;
}

/// 会话当前生效的预设：会话投影优先，新建会话在投影到达前用 Host 默认值。
String? effectiveAgentPresetId({
  required String? sessionPreset,
  required List<AgentPresetInfo>? presets,
}) => sessionPreset ?? (presets == null ? null : defaultAgentPresetId(presets));

String agentPresetDisplayName(String? id, AgentPresetInfo? preset) {
  final name = preset?.name?.trim();
  if (name != null && name.isNotEmpty) return name;
  return builtinAgentPresetNames[id] ?? id ?? '模式';
}

String? agentPresetDisplayDescription(AgentPresetInfo? preset) {
  final description = preset?.description?.trim();
  if (description != null && description.isNotEmpty) return description;
  return builtinAgentPresetDescriptions[preset?.id];
}

/// 预设加载失败时 Host 给出的原因；加载失败的模式不能选。
String? agentPresetBrokenReason(AgentPresetInfo preset) {
  final broken = preset.broken?.trim();
  return broken == null || broken.isEmpty ? null : broken;
}
