import 'dart:async';
import 'dart:io';

import 'package:dsh_android/ui/chat/chat_entries.dart';
import 'package:dsh_client/dsh_client.dart';

Future<void> main(List<String> args) async {
  final client = await DshClient.connect(
    launchUrl: args[0],
    readyTimeout: const Duration(seconds: 20),
  );
  final transcript = ChatTranscript();
  try {
    final sub = client
        .watch(args[1], options: const WatchOptions(maxMessages: 500))
        .listen(transcript.apply);
    await Future<void>.delayed(const Duration(seconds: 5));
    await sub.cancel();
    final entries = buildChatEntries(transcript.items, transcript.turns);
    stdout.writeln(
      'items=${transcript.items.length} entries=${entries.length} turns=${transcript.turns.length}',
    );
    for (final entry in entries) {
      switch (entry) {
        case ChatItemEntry(:final item):
          final seq = switch (item) {
            UserChatItem(:final seq) => seq,
            AssistantChatItem(:final seq) => seq,
            ToolChatItem(:final seq) => seq,
            NoticeChatItem(:final seq) => seq,
          };
          if (seq == null || seq < 4790 || seq > 4840) continue;
          stdout.writeln(
            '$seq ${item.runtimeType} ${item.key} ${item is ToolChatItem ? '${item.name} status=${item.status.name}' : ''}',
          );
        case ToolGroupEntry(:final tools):
          final seq = tools.first.seq;
          if (seq == null || seq < 4790 || seq > 4840) continue;
          stdout.writeln(
            'GROUP $seq count=${tools.length} first=${tools.first.name}',
          );
        case TurnProcessEntry(:final startSeq):
          if (startSeq < 4790 || startSeq > 4840) continue;
          stdout.writeln('PROCESS $startSeq');
        case TurnDeliverablesEntry(:final turn, :final files):
          stdout.writeln('DELIVERABLES turn=$turn files=${files.length}');
        case TurnFooterEntry(:final trace):
          stdout.writeln('FOOTER ${trace.startSeq} steps=${trace.steps}');
      }
    }
  } finally {
    await client.close();
  }
}
