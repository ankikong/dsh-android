// Read-only session inspector for UI debugging. Does not persist credentials.
// Usage:
//   dart run tool/inspect_session.dart "$DSH_PROBE_URL" "title substring"
import 'dart:async';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';

Future<void> main(List<String> args) async {
  if (args.length < 2) {
    stderr.writeln(
      '用法: dart run tool/inspect_session.dart "<dsh web url>" "<title substring>"',
    );
    exitCode = 64;
    return;
  }
  final client = await DshClient.connect(
    launchUrl: args[0],
    readyTimeout: const Duration(seconds: 20),
  );
  try {
    final sessions = await client.listSessions();
    stdout.writeln('sessions=${sessions.length}');
    if (args[1] == '--all') {
      for (final s in sessions) {
        stdout.writeln(
          '${s.sessionId} | ${s.title ?? '(untitled)'} | cwd=${s.cwd} | running=${s.running} | origin=${s.origin} | updated=${s.updatedAt}',
        );
      }
      return;
    }
    final matches = sessions
        .where(
          (s) => (s.title ?? '').toLowerCase().contains(args[1].toLowerCase()),
        )
        .toList();
    for (final s in matches) {
      stdout.writeln(
        'match: ${s.sessionId} | ${s.title} | cwd=${s.cwd} | running=${s.running} | updated=${s.updatedAt}',
      );
    }
    if (matches.isEmpty) return;
    final session = matches.first;
    final transcript = ChatTranscript();
    var events = 0;
    final sub = client
        .watch(session.sessionId, options: const WatchOptions(maxMessages: 500))
        .listen((event) {
          events++;
          transcript.apply(event);
        }, onError: (Object e) => stdout.writeln('watch error: $e'));
    await Future<void>.delayed(const Duration(seconds: 4));
    await sub.cancel();
    stdout.writeln(
      'events=$events cursor=${transcript.cursor} items=${transcript.items.length} running=${transcript.running} turns=${transcript.turns.length}',
    );
    final counts = <String, int>{};
    for (final e in transcript.events) {
      counts[e.type] = (counts[e.type] ?? 0) + 1;
    }
    stdout.writeln(
      'loaded=${transcript.events.length} oldest=${transcript.oldestSeq} newest=${transcript.newestSeq} hasMore=${transcript.hasMoreHistory} types=$counts',
    );
    for (final t in transcript.turns.take(5)) {
      stdout.writeln(
        'TURN ${t.turn} start=${t.startSeq} end=${t.endSeq} reason=${t.endReason?.kind} spans=${t.spans.length}',
      );
    }
    for (final item in transcript.items) {
      switch (item) {
        case UserChatItem():
          stdout.writeln(
            'USER  key=${item.key} seq=${item.seq} text=${_short(item.text)}',
          );
        case AssistantChatItem():
          stdout.writeln(
            'ASSIST key=${item.key} seq=${item.seq} streaming=${item.streaming} text=${item.text.length} reasoning=${item.reasoning.length} interrupted=${item.interrupted}',
          );
        case ToolChatItem():
          stdout.writeln(
            'TOOL  key=${item.key} callId=${item.callId} name=${item.name} status=${item.status.name} args=${_short(item.arguments)} result=${item.resultParts.length}',
          );
        case NoticeChatItem():
          stdout.writeln(
            'NOTE  key=${item.key} seq=${item.seq} kind=${item.kind} text=${_short(item.text)}',
          );
      }
    }
  } finally {
    await client.close();
  }
}

String _short(String text) {
  final one = text.replaceAll('\n', ' ');
  return one.length <= 140 ? one : '${one.substring(0, 140)}…';
}
