// Protocol-level interaction probe against a running mock OpenAI server:
// provider config → streamed text → bash tool/approval → ask_user_question → stop.
//
// Start the server first:
//   dart run tool/mock_openai_server.dart --port 18080
// Then:
//   dart run tool/interaction_probe.dart "dsh web: http://127.0.0.1:PORT/?token=..."
import 'dart:async';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';

Future<void> main(List<String> args) async {
  final raw = args.isNotEmpty
      ? args.first
      : Platform.environment['DSH_PROBE_URL'];
  if (raw == null || raw.isEmpty) {
    stderr.writeln('用法: dart run tool/interaction_probe.dart "dsh web: ..."');
    exitCode = 64;
    return;
  }
  final client = await DshClient.connect(
    launchUrl: raw,
    readyTimeout: const Duration(seconds: 20),
  );
  try {
    await configure(client);
    await scenario(client, 'hello', 'say hello');
    await scenario(client, 'run', 'run the mock tool');
    await scenario(
      client,
      'run-readonly',
      'run the mock tool',
      permissionPreset: 'read-only',
    );
    await scenario(client, 'approval', 'approval test');
    await scenario(client, 'ask', 'ask me a question');
    await scenario(
      client,
      'slow',
      'slow stream please',
      cancelAfter: const Duration(milliseconds: 1200),
    );
  } finally {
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
  ModelCatalog catalog;
  try {
    catalog = await client.listModels();
  } on DshHttpException catch (e) {
    if (e.statusCode != 404) rethrow;
    catalog = ModelCatalog.fromJson(await client.rpc.call('models/catalog'));
  }
  stdout.writeln(
    'catalog: ${catalog.groups.map((g) => '${g.id}:${g.models.map((m) => m.id).join('|')}').join(', ')}',
  );
  final presets = await client.permissionPresets();
  stdout.writeln(
    'permission presets: ${presets.options.map((o) => o.value).join(', ')} default=${presets.defaultPreset}',
  );
}

Future<void> scenario(
  DshClient client,
  String name,
  String prompt, {
  Duration? cancelAfter,
  String? permissionPreset,
}) async {
  stdout.writeln('\n=== $name ===');
  final created = await client.createSession();
  await client.setModel(
    created.sessionId,
    provider: 'mock',
    model: 'mock-model',
  );
  if (permissionPreset != null) {
    await client.setPermissionPreset(created.sessionId, permissionPreset);
  }
  final transcript = ChatTranscript();
  var approvals = 0;
  var questions = 0;
  final sub = client
      .watch(created.sessionId, options: WatchOptions(
          maxMessages: 100,
          activate: true,
          onActivationChecked: (ok) => stdout.writeln('activation checked: $ok'),
        ))
      .listen((event) async {
        if (event is ApprovalRequestedEvent) {
          approvals++;
          stdout.writeln(
            'APPROVAL: ${event.request.toolName} ${event.request.reason ?? ''}',
          );
          try {
            await client.respondApproval(
              event.request,
              ApprovalDecision.allowOnce,
            );
            stdout.writeln('APPROVAL: allowed-once');
          } catch (e) {
            stdout.writeln('APPROVAL ERROR: $e');
          }
        } else if (event is UserQuestionRequestedEvent) {
          questions++;
          stdout.writeln(
            'QUESTION: ${event.request.questions.map((q) => q.question).join(' | ')}',
          );
          final answers = [
            for (final q in event.request.questions)
              QuestionAnswer(
                q.id,
                selected: q.options.isEmpty
                    ? const []
                    : [q.options.first.label],
              ),
          ];
          try {
            await client.answerQuestion(event.request, answers);
            stdout.writeln(
              'QUESTION: answered ${answers.map((a) => a.selected.join('+')).join(',')}',
            );
          } catch (e) {
            stdout.writeln('QUESTION ERROR: $e');
          }
        } else if (event is HostRequestCancelledEvent) {
          stdout.writeln('HOST REQUEST CANCELLED: ${event.eventId}');
        }
        try {
          transcript.apply(event);
        } catch (e) {
          stdout.writeln('transcript error: $e');
        }
      });
  await Future<void>.delayed(const Duration(milliseconds: 900));
  try {
    await client.prompt(created.sessionId, prompt);
    stdout.writeln('prompt accepted');
  } catch (e) {
    stdout.writeln('prompt failed: $e');
  }
  if (cancelAfter != null) {
    await Future<void>.delayed(cancelAfter);
    try {
      await client.cancel(created.sessionId);
      stdout.writeln('cancel sent');
    } catch (e) {
      stdout.writeln('cancel failed: $e');
    }
  }
  final end = DateTime.now().add(const Duration(seconds: 15));
  var sawRunning = false;
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (transcript.running) sawRunning = true;
    if (sawRunning && !transcript.running) break;
    if (!sawRunning && transcript.items.any((i) => i is NoticeChatItem)) break;
  }
  stdout.writeln(
    'running=${transcript.running} items=${transcript.items.length} approvals=$approvals questions=$questions',
  );
  for (final item in transcript.items) {
    final text = switch (item) {
      UserChatItem() => item.text,
      AssistantChatItem() => item.text,
      ToolChatItem() =>
        '${item.name} status=${item.status.name} result=${item.resultText}',
      NoticeChatItem() => '${item.kind}: ${item.text}',
    };
    stdout.writeln('- ${item.runtimeType}: $text');
  }
  await sub.cancel();
}
