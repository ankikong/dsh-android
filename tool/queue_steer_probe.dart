// 运行中 queue / steer 协议探针：确认 Host 接受两种 mode，并分别进入
// `next-turn`（steering=false）与 `next-step`（steering=true）。
//
// 先起 mock provider：
//   dart run tool/mock_openai_server.dart --port 18080
// 再对临时 Host 运行：
//   dart run tool/queue_steer_probe.dart "dsh web: http://127.0.0.1:PORT/?token=…"
import 'dart:async';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';

Future<void> main(List<String> args) async {
  final raw = args.isNotEmpty
      ? args.first
      : Platform.environment['DSH_PROBE_URL'];
  if (raw == null || raw.isEmpty) {
    stderr.writeln(
      '用法: dart run tool/queue_steer_probe.dart "dsh web: http://.../?token=..."',
    );
    exitCode = 64;
    return;
  }
  final client = await DshClient.connect(
    launchUrl: raw,
    readyTimeout: const Duration(seconds: 20),
  );
  StreamSubscription<DshEvent>? sub;
  try {
    await configure(client);
    final sid = (await client.createSession()).sessionId;
    stdout.writeln('session: $sid');
    await client.setModel(sid, provider: 'mock', model: 'mock-model');
    final transcript = ChatTranscript();
    sub = client
        .watch(
          sid,
          options: const WatchOptions(maxMessages: 200, activate: true),
        )
        .listen(
          transcript.apply,
          onError: (Object e) => stdout.writeln('watch error: $e'),
        );
    await Future<void>.delayed(const Duration(milliseconds: 800));

    final first = await client.prompt(
      sid,
      'slow stream please',
      mode: PromptMode.queue,
    );
    stdout.writeln('first prompt accepted: $first');
    for (var i = 0; i < 100 && !transcript.running; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    stdout.writeln('running=${transcript.running}');

    final queued = await client.prompt(
      sid,
      'QUEUED_NEXT_TURN',
      mode: PromptMode.queue,
    );
    final steer = await client.prompt(
      sid,
      'STEER_NEXT_STEP',
      mode: PromptMode.steer,
    );
    stdout.writeln('queue accepted: $queued');
    stdout.writeln('steer accepted: $steer');
    await Future<void>.delayed(const Duration(milliseconds: 1500));

    for (final item in transcript.inbox) {
      stdout.writeln(
        'inbox: steering=${item.steering} requestId=${item.requestId} '
        'text=${item.text}',
      );
    }
    final queueOk = transcript.inbox.any(
      (i) => i.requestId == queued && !i.steering,
    );
    final steerOk = transcript.inbox.any(
      (i) => i.requestId == steer && i.steering,
    );
    stdout.writeln(
      'RESULT queue_in_next_turn=$queueOk steer_in_next_step=$steerOk',
    );
    await client.cancel(sid);
    await Future<void>.delayed(const Duration(milliseconds: 600));
  } finally {
    await sub?.cancel();
    await client.close();
  }
}

Future<void> configure(DshClient client) async {
  await client.saveProvider(
    const ProviderProfile(
      route: 'mock',
      displayName: 'Mock',
      api: 'openai-completions',
      baseUrl: 'http://127.0.0.1:18080/v1',
      apiKeyEnv: 'MOCK_API_KEY',
      models: [ProviderModelSpec(id: 'mock-model', name: 'Mock Model')],
    ),
  );
  await client.setProviderKey('mock-key', ref: 'MOCK_API_KEY');
  stdout.writeln('provider configured');
}
