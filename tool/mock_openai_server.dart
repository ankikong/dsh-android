// A tiny OpenAI-compatible server for end-to-end UI/protocol tests.
//
// Scenarios are chosen from the last user message of the main chat request:
//   "run"  → a bash tool call (which may ask the user for approval)
//   "ask"  → an ask_user_question tool call
//   "deliver" → a present call for a file the server writes under /tmp
//   "slow" → a slow streamed answer (for the stop button)
//   other  → a short streamed answer
// A request carrying a tool result returns a final text answer.
//
// Usage:
//   dart run tool/mock_openai_server.dart [--port 18080]
import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// `deliver` 场景写文件的目录；交付探针把会话 cwd 指到同一目录。
const deliverWorkspace = '/tmp/dsh-deliver-workspace';

Future<void> main(List<String> args) async {
  var port = 18080;
  final i = args.indexOf('--port');
  if (i >= 0 && i + 1 < args.length) port = int.parse(args[i + 1]);
  final server = await MockOpenAiServer.start(port: port);
  stdout.writeln('mock OpenAI at ${server.baseUrl}');
}

class MockOpenAiServer {
  MockOpenAiServer._(this._server);

  final HttpServer _server;

  String get baseUrl => 'http://127.0.0.1:${_server.port}/v1';

  static Future<MockOpenAiServer> start({int port = 0}) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    final mock = MockOpenAiServer._(server);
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
              'context_window': 128000,
              'max_tokens': 4096,
            },
          ],
        }),
      );
      await request.response.close();
      return;
    }
    if (!request.uri.path.endsWith('/chat/completions')) {
      request.response.statusCode = 404;
      await request.response.close();
      return;
    }
    final body = await utf8.decoder.bind(request).join();
    final decoded = body.isEmpty
        ? const <String, Object?>{}
        : jsonDecode(body) as Map<String, Object?>;
    final messages = (decoded['messages'] as List?) ?? const [];
    final stream = decoded['stream'] == true;
    final lastUser = _lastUserText(messages);
    final hasToolResult = _hasToolResultAfterLastUser(messages);
    final main = messages.length >= 4;
    stdout.writeln(
      'mock: stream=$stream messages=${messages.length} last=$lastUser tools=$hasToolResult',
    );
    for (final m in messages) {
      if (m is Map) {
        final c = m['content'];
        final t = c is String
            ? c
            : c is List
            ? c.map((p) => p is Map ? p['text'] : '').join(' ')
            : '';
        stdout.writeln(
          '  role=${m['role']} text=${t.length > 100 ? '${t.substring(0, 100)}…' : t}',
        );
      }
    }
    if (!stream) {
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode(_completionJson(_reply(lastUser, hasToolResult, main))),
      );
      await request.response.close();
      return;
    }
    request.response.headers.contentType = ContentType(
      'text',
      'event-stream',
      charset: 'utf-8',
    );
    final reply = _reply(lastUser, hasToolResult, main);
    if (reply.slow) {
      for (var n = 0; n < 300; n++) {
        await _chunk(request.response, n == 0 ? 'Slow' : ' stream');
        await Future<void>.delayed(const Duration(milliseconds: 220));
      }
      await _chunk(request.response, '', finish: 'stop');
    } else if (reply.tool != null) {
      await _toolChunk(request.response, reply.tool!);
    } else {
      final parts = reply.text.split(' ');
      for (var n = 0; n < parts.length; n++) {
        await _chunk(request.response, n == 0 ? parts[n] : ' ${parts[n]}');
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
      await _chunk(request.response, '', finish: 'stop');
    }
    request.response.write('data: [DONE]\n\n');
    await request.response.close();
  }

  static String _lastUserText(List messages) {
    for (final m in messages.reversed) {
      if (m is! Map || m['role'] != 'user') continue;
      final content = m['content'];
      final text = content is String
          ? content
          : content is List
          ? content
                .whereType<Map>()
                .map((p) => p['text'])
                .whereType<String>()
                .join(' ')
          : '';
      // The agent loop appends one or more <system-reminder> user messages
      // after the actual prompt; keep looking for the real prompt.
      if (text.trimLeft().startsWith('<system-reminder>')) continue;
      return text;
    }
    return '';
  }

  static bool _hasToolResultAfterLastUser(List messages) {
    var seenUser = false;
    for (final m in messages.reversed) {
      if (m is! Map) continue;
      if (m['role'] == 'tool') return true;
      if (m['role'] == 'user') {
        return false;
      }
    }
    return seenUser;
  }

  static _Reply _reply(String lastUser, bool hasToolResult, bool main) {
    if (hasToolResult) return const _Reply(text: '工具结果已收到，任务完成。');
    if (main && lastUser.contains('run')) {
      return const _Reply(
        text: '',
        tool: _ToolCall(
          name: 'bash',
          arguments:
              '{"command":"echo mock-tool-ok","description":"运行 mock 工具"}',
        ),
      );
    }
    if (main && lastUser.contains('approval')) {
      return const _Reply(
        text: '',
        tool: _ToolCall(
          name: 'bash',
          arguments: '{"command":"echo approved","sandbox_permissions":"danger-full-access","justification":"run a harmless approval test","description":"approval probe"}',
        ),
      );
    }
    if (main && lastUser.contains('ask')) {
      return const _Reply(
        text: '',
        tool: _ToolCall(
          name: 'ask_user_question',
          arguments: '{"questions":[{"id":"q1","header":"确认","question":"要继续执行吗？","options":[{"label":"继续","description":"继续运行 mock 任务"},{"label":"停止"}]}]}',
        ),
      );
    }
    if (main && lastUser.contains('deliver')) {
      // present 只接受已存在的普通文件；场景自己造一个，探针不必先写。
      final file = File('$deliverWorkspace/report.md');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync('# 交付验证\n\nmock present 场景。\n');
      return _Reply(
        text: '',
        tool: _ToolCall(
          name: 'present',
          arguments:
              '{"files":[{"path":"${file.path}","description":"mock 交付文件"}]}',
        ),
      );
    }
    if (main && lastUser.contains('slow')) {
      return const _Reply(text: '', slow: true);
    }
    return const _Reply(text: 'Hello from mock');
  }

  static Map<String, Object?> _completionJson(_Reply reply) => {
    'id': 'mock-1',
    'object': 'chat.completion',
    'created': 0,
    'model': 'mock-model',
    'choices': [
      {
        'index': 0,
        'message': reply.tool == null
            ? {'role': 'assistant', 'content': reply.text}
            : {
                'role': 'assistant',
                'content': null,
                'tool_calls': [
                  {
                    'id': 'call_mock_1',
                    'type': 'function',
                    'function': {
                      'name': reply.tool!.name,
                      'arguments': reply.tool!.arguments,
                    },
                  },
                ],
              },
        'finish_reason': reply.tool == null ? 'stop' : 'tool_calls',
      },
    ],
    'usage': {'prompt_tokens': 1, 'completion_tokens': 3, 'total_tokens': 4},
  };

  static Future<void> _chunk(
    HttpResponse response,
    String content, {
    String? finish,
  }) async {
    response.write(
      'data: ${jsonEncode({
        'id': 'mock-1',
        'object': 'chat.completion.chunk',
        'created': 0,
        'model': 'mock-model',
        'choices': [
          {
            'index': 0,
            'delta': {'content': content},
            'finish_reason': finish,
          },
        ],
      })}\n\n',
    );
    await response.flush();
  }

  static Future<void> _toolChunk(HttpResponse response, _ToolCall tool) async {
    response.write(
      'data: ${jsonEncode({
        'id': 'mock-1',
        'object': 'chat.completion.chunk',
        'created': 0,
        'model': 'mock-model',
        'choices': [
          {
            'index': 0,
            'delta': {
              'role': 'assistant',
              'tool_calls': [
                {
                  'index': 0,
                  'id': 'call_mock_1',
                  'type': 'function',
                  'function': {'name': tool.name, 'arguments': tool.arguments},
                },
              ],
            },
            'finish_reason': 'tool_calls',
          },
        ],
      })}\n\n',
    );
    await response.flush();
  }
}

class _Reply {
  const _Reply({required this.text, this.tool, this.slow = false});
  final String text;
  final _ToolCall? tool;
  final bool slow;
}

class _ToolCall {
  const _ToolCall({required this.name, required this.arguments});
  final String name;
  final String arguments;
}
