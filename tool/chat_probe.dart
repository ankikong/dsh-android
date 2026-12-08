// 聊天探针：对真实 dsh web 建会话、watch、发一条消息并打印事件/转录摘要。
// 只用于开发验证；不写入凭据。
import 'dart:async';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';

Future<void> main(List<String> args) async {
  final raw = args.isNotEmpty
      ? args.first
      : Platform.environment['DSH_PROBE_URL'];
  if (raw == null || raw.trim().isEmpty) {
    stderr.writeln(
      '用法: dart run tool/chat_probe.dart "dsh web: http://.../?token=..."',
    );
    exitCode = 64;
    return;
  }
  final client = await DshClient.connect(
    launchUrl: raw,
    readyTimeout: const Duration(seconds: 20),
  );
  final transcript = ChatTranscript();
  StreamSubscription<DshEvent>? sub;
  try {
    final created = await client.createSession();
    stdout.writeln('session: ${created.sessionId}');
    final done = Completer<void>();
    sub = client
        .watch(created.sessionId, options: const WatchOptions(maxMessages: 200))
        .listen(
          (event) {
            stdout.writeln('event: ${event.runtimeType}');
            try {
              transcript.apply(event);
            } catch (e) {
              stdout.writeln('transcript error: $e');
            }
          },
          onError: (Object e) {
            stdout.writeln('watch error: $e');
            if (!done.isCompleted) done.complete();
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
        );
    await Future<void>.delayed(const Duration(seconds: 2));
    stdout.writeln(
      'title=${transcript.title} running=${transcript.running} items=${transcript.items.length}',
    );
    try {
      final id = await client.prompt(created.sessionId, '你好，简单介绍一下你自己');
      stdout.writeln('prompt accepted: $id');
    } catch (e) {
      stdout.writeln('prompt failed: $e');
    }
    await Future<void>.delayed(const Duration(seconds: 8));
    stdout.writeln(
      'items=${transcript.items.length} running=${transcript.running} approvals=${transcript.pendingApprovals.length}',
    );
    for (final item in transcript.items.take(8)) {
      final kind = item.runtimeType;
      final text = switch (item) {
        UserChatItem() => item.text,
        AssistantChatItem() => item.text,
        ToolChatItem() => '${item.name} ${item.status.name}',
        NoticeChatItem() => '${item.kind}: ${item.text}',
      };
      stdout.writeln(
        '- $kind ${text.length > 80 ? '${text.substring(0, 80)}…' : text}',
      );
    }
  } finally {
    await sub?.cancel();
    await client.close();
  }
}
