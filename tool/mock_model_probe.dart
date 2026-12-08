// End-to-end probe with a local OpenAI-compatible mock model:
//   provider settings → model catalog → session → streamed assistant text.
//
// Usage: dart run tool/mock_model_probe.dart "dsh web: http://127.0.0.1:PORT/?token=..."
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';

Future<void> main(List<String> args) async {
  final raw = args.isNotEmpty
      ? args.first
      : Platform.environment['DSH_PROBE_URL'];
  if (raw == null || raw.isEmpty) {
    stderr.writeln('用法: dart run tool/mock_model_probe.dart "dsh web: ..."');
    exitCode = 64;
    return;
  }
  final server = await MockModelServer.start();
  stdout.writeln('mock model at ${server.baseUrl}');
  final client = await DshClient.connect(
    launchUrl: raw,
    readyTimeout: const Duration(seconds: 20),
  );
  try {
    final section = await client.providerSettings();
    stdout.writeln(
      'pi-ai settings: ${section == null ? 'missing' : '${section.profiles.length} profiles, revision ${section.revision}'}',
    );
    final settings = await client.saveProvider(
      ProviderProfile(
        route: 'mock',
        displayName: 'Mock',
        api: 'openai-completions',
        baseUrl: server.baseUrl,
        apiKeyEnv: 'MOCK_API_KEY',
        models: const [ProviderModelSpec(id: 'mock-model', name: 'Mock Model')],
      ),
    );
    stdout.writeln(
      'saved provider; routes=${settings.profiles.map((p) => p.route).join(',')}',
    );
    await client.setProviderKey('mock-key', ref: 'MOCK_API_KEY');
    ModelCatalog models;
    try {
      models = await client.listModels();
    } on DshHttpException catch (e) {
      if (e.statusCode != 404) rethrow;
      models = ModelCatalog.fromJson(await client.rpc.call('models/catalog'));
    }
    stdout.writeln(
      'catalog groups=${models.groups.map((g) => '${g.id}:${g.models.map((m) => m.id).join('|')}').join(', ')}',
    );

    final created = await client.createSession();
    stdout.writeln('session=${created.sessionId}');
    await client.setModel(
      created.sessionId,
      provider: 'mock',
      model: 'mock-model',
    );
    final transcript = ChatTranscript();
    final sub = client
        .watch(created.sessionId, options: const WatchOptions(maxMessages: 100))
        .listen((event) {
          stdout.writeln('event ${event.runtimeType}');
          transcript.apply(event);
        });
    await Future<void>.delayed(const Duration(seconds: 1));
    await client.prompt(created.sessionId, 'say hello');
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final text = transcript.items
          .whereType<AssistantChatItem>()
          .map((i) => i.text)
          .join();
      if (text.contains('Hello from mock') && !transcript.running) break;
    }
    stdout.writeln(
      'running=${transcript.running} items=${transcript.items.length}',
    );
    for (final item in transcript.items) {
      final text = switch (item) {
        UserChatItem() => item.text,
        AssistantChatItem() => item.text,
        ToolChatItem() => '${item.name} ${item.status.name}',
        NoticeChatItem() => '${item.kind}: ${item.text}',
      };
      stdout.writeln('- ${item.runtimeType}: $text');
    }
    await sub.cancel();
  } finally {
    await client.close();
    await server.close();
  }
}

class MockModelServer {
  MockModelServer._(this._server);

  final HttpServer _server;

  String get baseUrl => 'http://127.0.0.1:${_server.port}/v1';

  static Future<MockModelServer> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final mock = MockModelServer._(server);
    server.listen(mock._handle);
    return mock;
  }

  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    if (request.uri.path.endsWith('/models')) {
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'object': 'list',
          'data': [
            {
              'id': 'mock-model',
              'object': 'model',
              'created': 0,
              'owned_by': 'mock',
            },
          ],
        }),
      );
      await request.response.close();
      return;
    }
    if (request.uri.path.endsWith('/chat/completions')) {
      final body = await utf8.decoder.bind(request).join();
      final decoded = body.isEmpty
          ? const <String, Object?>{}
          : jsonDecode(body) as Map<String, Object?>;
      final stream = decoded['stream'] == true;
      stdout.writeln(
        'mock request: model=${decoded['model']} stream=$stream messages=${(decoded['messages'] as List?)?.length}',
      );
      if (!stream) {
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'id': 'mock-1',
            'object': 'chat.completion',
            'created': 0,
            'model': 'mock-model',
            'choices': [
              {
                'index': 0,
                'message': {'role': 'assistant', 'content': 'Hello from mock'},
                'finish_reason': 'stop',
              },
            ],
            'usage': {
              'prompt_tokens': 1,
              'completion_tokens': 3,
              'total_tokens': 4,
            },
          }),
        );
        await request.response.close();
        return;
      }
      request.response.headers.contentType = ContentType(
        'text',
        'event-stream',
        charset: 'utf-8',
      );
      Future<void> chunk(
        String content, {
        String? finish,
        Map<String, Object?>? extra,
      }) async {
        request.response.write(
          'data: ${jsonEncode({
            'id': 'mock-1',
            'object': 'chat.completion.chunk',
            'created': 0,
            'model': 'mock-model',
            'choices': [
              {
                'index': 0,
                'delta': {'content': content, ...?extra},
                'finish_reason': finish,
              },
            ],
          })}\n\n',
        );
        await request.response.flush();
      }

      for (final word in ['Hello', ' from', ' mock']) {
        await chunk(word);
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
      await chunk('', finish: 'stop');
      request.response.write('data: [DONE]\n\n');
      await request.response.close();
      return;
    }
    request.response.statusCode = 404;
    await request.response.close();
  }
}
