import 'dart:async';
import 'dart:io';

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
    var count = 0;
    for (final item in transcript.items.whereType<ToolChatItem>()) {
      if (item.name != 'read_image' && item.name != 'read') continue;
      stdout.writeln(
        '${item.name} ${item.callId} status=${item.status.name} args=${item.arguments.substring(0, item.arguments.length.clamp(0, 160))}',
      );
      for (final part in item.resultParts) {
        stdout.writeln(
          '  part=${part.runtimeType}${part is ImagePart ? ' id=${part.attachment.attachmentId} media=${part.attachment.mediaType} bytes=${part.attachment.bytes}' : ''}',
        );
      }
      if (++count >= 8) break;
    }
    stdout.writeln('matches=$count');
  } finally {
    await client.close();
  }
}
