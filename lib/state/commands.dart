import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection.dart';

/// Where a slash command runs.
enum SlashCommandKind { app, host }

class SlashCommandInfo {
  const SlashCommandInfo({
    required this.name,
    required this.label,
    required this.description,
    this.hint,
    this.kind = SlashCommandKind.host,
  });

  final String name;
  final String label;
  final String description;
  final String? hint;
  final SlashCommandKind kind;

  bool get takesInput => hint != null;
}

const builtinSlashCommands = <SlashCommandInfo>[
  SlashCommandInfo(
    name: 'new',
    label: '新对话',
    description: '开始一个新对话',
    kind: SlashCommandKind.app,
  ),
  SlashCommandInfo(
    name: 'model',
    label: '模型',
    description: '切换模型与思考深度',
    kind: SlashCommandKind.app,
  ),
  SlashCommandInfo(name: 'compact', label: '压缩', description: '压缩以上对话内容，腾出上下文'),
  SlashCommandInfo(
    name: 'permission',
    label: '权限',
    description: '切换权限预设（沙箱模式与审批策略）',
    hint: '<预设名>',
  ),
  SlashCommandInfo(
    name: 'plan',
    label: '计划',
    description: '进入或退出计划模式',
    hint: '[off | 要求]',
  ),
  SlashCommandInfo(
    name: 'goal',
    label: '目标',
    description: '设置或查看长期任务目标',
    hint: '[目标 | clear | pause | resume]',
  ),
];

const _labels = <String, ({String label, String description, String? hint})>{
  'compact': (label: '压缩', description: '压缩以上对话内容，腾出上下文', hint: null),
  'permission': (label: '权限', description: '切换权限预设（沙箱模式与审批策略）', hint: '<预设名>'),
  'plan': (label: '计划', description: '进入或退出计划模式', hint: '[off | 要求]'),
  'goal': (
    label: '目标',
    description: '设置或查看长期任务目标',
    hint: '[目标 | clear | pause | resume]',
  ),
};

/// Host `commands/list` + the app commands. Falls back to the built-in catalog
/// when the Host has no command surface.
final slashCommandsProvider = FutureProvider.autoDispose
    .family<List<SlashCommandInfo>, String>((ref, sessionId) async {
      final client = ref.watch(connectionProvider).value?.client;
      var host = const <SlashCommandInfo>[];
      if (client != null) {
        try {
          final value = await client.rpc.call('commands/list', {
            'agentId': sessionId,
          });
          if (value is List) {
            host = [
              for (final item in value)
                if (item is Map && item['name'] is String)
                  _fromHost(item, item['name'] as String),
            ];
          }
        } catch (_) {
          // Older Hosts without commands/list: built-ins still work.
        }
      }
      final app = builtinSlashCommands.where(
        (c) => c.kind == SlashCommandKind.app,
      );
      final names = {for (final c in app) c.name};
      return [...app, ...host.where((c) => !names.contains(c.name))];
    });

SlashCommandInfo _fromHost(Map<dynamic, dynamic> item, String name) {
  final face = _labels[name];
  final input = item['input'];
  final hostHint = input is Map && input['hint'] is String
      ? input['hint'] as String
      : null;
  return SlashCommandInfo(
    name: name,
    label: face?.label ?? name,
    description:
        face?.description ??
        (item['description'] is String ? item['description'] as String : ''),
    hint: input is Map ? (face?.hint ?? hostHint ?? '') : null,
  );
}

/// `/comp` → `comp`; null when the draft is not a slash line.
String? slashToken(String text) {
  final trimmed = text.trimLeft();
  if (!trimmed.startsWith('/') || trimmed.contains('\n')) return null;
  final token = trimmed.substring(1);
  if (token.contains(' ')) return null;
  return token;
}

List<SlashCommandInfo> filterSlashCommands(
  List<SlashCommandInfo> commands,
  String token,
) {
  final folded = token.toLowerCase();
  if (folded.isEmpty) return commands;
  return [
    for (final command in commands)
      if (command.name.toLowerCase().startsWith(folded) ||
          command.label.contains(token))
        command,
  ];
}

String? resolveSlashCommand(List<SlashCommandInfo> commands, String token) {
  final folded = token.toLowerCase();
  for (final command in commands) {
    if (command.name.toLowerCase() == folded || command.label == token) {
      return command.name;
    }
  }
  return null;
}
