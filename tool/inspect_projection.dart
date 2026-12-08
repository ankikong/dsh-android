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
    await Future<void>.delayed(const Duration(seconds: 4));
    await sub.cancel();
    stdout.writeln('permission=${transcript.projections.permissionPreset}');
    stdout.writeln('tokenUsage=${transcript.projections.tokenUsage}');
    stdout.writeln('values=${transcript.projections.values}');
    stdout.writeln('model=${transcript.projections.nextModel}');
  } finally {
    await client.close();
  }
}
