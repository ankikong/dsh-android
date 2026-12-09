// Protocol-level probe for the deliverables card:
// provider config → session → mock model calls `present` → durable
// `deliverables/presented` → buildChatEntries produces TurnDeliverablesEntry.
//
// Start the mock first (it writes /tmp/dsh-deliver-workspace/report.md):
//   dart run tool/mock_openai_server.dart --port 18080
// Then against the printed `dsh web` URL:
//   dart run tool/deliverables_probe.dart "dsh web: http://127.0.0.1:PORT/?token=..."
import 'dart:async';
import 'dart:io';

import 'package:dsh_android/ui/chat/chat_entries.dart';
import 'package:dsh_client/dsh_client.dart';

const _workspace = '/tmp/dsh-deliver-workspace';

Future<void> main(List<String> args) async {
  final raw = args.isNotEmpty
      ? args.first
      : Platform.environment['DSH_PROBE_URL'];
  if (raw == null || raw.isEmpty) {
    stderr.writeln('用法: dart run tool/deliverables_probe.dart "dsh web: ..."');
    exitCode = 64;
    return;
  }
  Directory(_workspace).createSync(recursive: true);
  final baseUrl =
      Platform.environment['MOCK_BASE_URL'] ?? 'http://127.0.0.1:18080/v1';
  final client = await DshClient.connect(
    launchUrl: raw,
    readyTimeout: const Duration(seconds: 20),
  );
  try {
    await client.saveProvider(
      ProviderProfile(
        route: 'mock',
        displayName: 'Mock',
        api: 'openai-completions',
        baseUrl: baseUrl,
        apiKeyEnv: 'MOCK_API_KEY',
        models: const [ProviderModelSpec(id: 'mock-model', name: 'Mock Model')],
      ),
    );
    await client.setProviderKey('mock-key', ref: 'MOCK_API_KEY');

    final created = await client.createSession(cwd: _workspace);
    stdout.writeln('session=${created.sessionId}');
    await client.setModel(
      created.sessionId,
      provider: 'mock',
      model: 'mock-model',
    );

    final transcript = ChatTranscript();
    final sub = client
        .watch(created.sessionId, options: const WatchOptions(maxMessages: 500))
        .listen((event) {
          transcript.apply(event);
          if (event is SessionLogEvent &&
              event.type == 'deliverables/presented') {
            stdout.writeln('event ${event.type} seq=${event.seq}');
          }
        });
    await Future<void>.delayed(const Duration(seconds: 1));
    await client.prompt(created.sessionId, 'deliver the mock report');

    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (!transcript.running &&
          transcript.items.any((item) => item is AssistantChatItem)) {
        break;
      }
    }

    final presented = presentedByTurn(transcript.events);
    stdout.writeln(
      'turns=${presented.length} '
      'files=${presented.values.expand((files) => files).length}',
    );
    for (final entry in presented.entries) {
      for (final file in entry.value) {
        stdout.writeln(
          'presented turn=${entry.key} path=${file.path} '
          'description=${file.description ?? ''}',
        );
      }
    }

    final entries = buildChatEntries(
      transcript.items,
      transcript.turns,
      presented: presented,
    );
    final cards = entries.whereType<TurnDeliverablesEntry>().toList();
    for (final card in cards) {
      stdout.writeln(
        'card turn=${card.turn} files=${card.files.map((f) => f.path).join(',')}',
      );
    }
    await sub.cancel();
    if (cards.isEmpty) {
      stderr.writeln('未生成交付卡：检查 mock 是否收到 deliver 场景，或 present 是否执行成功。');
      exitCode = 1;
    }
  } finally {
    await client.close();
  }
}
