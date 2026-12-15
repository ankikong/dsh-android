import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection.dart';

/// DSH Web 会话插件在 Host 的设置命名空间：`ui-conversation.busyEnter`
/// 就是「繁忙时的发送行为」（排队 / 插话）。
const _conversationSettingsNamespace = 'ui-conversation';
const _busyEnterField = 'busyEnter';

/// 解析 Host `ui-conversation.busyEnter`：只有明确的 `steer` 才是插话，
/// 其余（`queue`、缺失、未知值）都回退到排队。
PromptMode promptModeFromBusyEnter(Object? raw) =>
    raw == PromptMode.steer.wire ? PromptMode.steer : PromptMode.queue;

/// Host 配置的运行中默认发送方式。
///
/// 读 `settings/describe` 的 `ui-conversation` 命名空间；`value.busyEnter`
/// 已含 schema 默认（`queue`）、Host 组合层与用户覆盖层。连接、重连和
/// `settings/document-updated` 时重读；读不到或旧 Host 没有该设置时保持
/// `queue`，不写回 Host。
final serverBusyEnterProvider =
    NotifierProvider.autoDispose<ServerBusyEnterController, PromptMode>(
      ServerBusyEnterController.new,
    );

class ServerBusyEnterController extends Notifier<PromptMode> {
  int _generation = 0;

  @override
  PromptMode build() {
    final client = ref.watch(
      connectionProvider.select((state) => state.value?.client),
    );
    final generation = ++_generation;
    if (client == null) return PromptMode.queue;

    final subs = <StreamSubscription<Object?>>[
      client.hostEvents.listen((event) {
        if (!ref.mounted || generation != _generation) return;
        if (event is SettingsUpdatedEvent &&
            event.namespace == _conversationSettingsNamespace) {
          unawaited(_load(client, generation));
        }
      }),
      client.mux.generations.listen((_) {
        if (!ref.mounted || generation != _generation) return;
        unawaited(_load(client, generation));
      }),
    ];
    ref.onDispose(() {
      for (final sub in subs) {
        unawaited(sub.cancel());
      }
    });
    unawaited(_load(client, generation));
    return PromptMode.queue;
  }

  Future<void> _load(DshClient client, int generation) async {
    try {
      final section = await client.settingsSection(
        _conversationSettingsNamespace,
      );
      if (!ref.mounted || generation != _generation) return;
      state = promptModeFromBusyEnter(section?.value[_busyEnterField]);
    } on DshException {
      // 旧 Host 没有 settings/describe 或这个命名空间，或这一次读取失败：
      // 保留上一次值（首次连接时即 queue），重连/设置更新会再读。
    }
  }
}
