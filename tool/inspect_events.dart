// Print raw tool-related session log events since a seq, for UI debugging.
import 'dart:async';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';

Future<void> main(List<String> args) async {
  final url = args[0];
  final sessionId = args[1];
  final since = int.parse(args[2]);
  final client = await DshClient.connect(
    launchUrl: url,
    readyTimeout: const Duration(seconds: 20),
  );
  final transcript = ChatTranscript();
  try {
    final sub = client
        .watch(sessionId, options: const WatchOptions(maxMessages: 500))
        .listen(transcript.apply);
    await Future<void>.delayed(const Duration(seconds: 5));
    await sub.cancel();
    for (final e in transcript.events) {
      if (e.seq < since) continue;
      if (!e.type.startsWith('tool/')) continue;
      stdout.writeln('seq=${e.seq} type=${e.type} data=${e.data}');
    }
  } finally {
    await client.close();
  }
}
