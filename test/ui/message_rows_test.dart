import 'package:dsh_android/ui/chat/approval_card.dart';
import 'package:dsh_android/ui/chat/composer.dart';
import 'package:dsh_android/ui/chat/message_rows.dart';
import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/state/usage.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences prefs;

Widget wrap(Widget child) => ProviderScope(
  overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  child: MaterialApp(
    theme: buildLightTheme(),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  testWidgets('用户气泡显示正文和时间', (tester) async {
    final item = UserChatItem(
      seq: 1,
      time: DateTime(2026, 12, 8, 1, 2),
      text: '你好，测试',
      images: const [],
      files: const [],
    );
    await tester.pumpWidget(wrap(UserMessageRow(item: item)));
    expect(find.text('你好，测试'), findsOneWidget);
    expect(find.text('01:02'), findsOneWidget);
  });

  testWidgets('助手 Markdown 渲染', (tester) async {
    const item = AssistantChatItem(
      id: 'a1',
      text: '## 标题\n\n正文 **粗体**',
      reasoning: '',
    );
    await tester.pumpWidget(wrap(const AssistantMessageRow(item: item)));
    await tester.pumpAndSettle();
    expect(find.textContaining('标题'), findsOneWidget);
    expect(find.textContaining('正文'), findsOneWidget);
  });

  testWidgets('流式思考自动显示内容，结束后收起为预览', (tester) async {
    const streaming = AssistantChatItem(
      id: 'd1',
      text: '',
      reasoning: '先看看目录结构\n再看文件内容',
      streaming: true,
    );
    await tester.pumpWidget(wrap(const AssistantMessageRow(item: streaming)));
    expect(find.text('思考中'), findsOneWidget);
    expect(find.textContaining('先看看目录结构'), findsOneWidget);
    expect(find.byKey(const ValueKey('streaming-cursor')), findsNothing);

    const done = AssistantChatItem(
      id: 'a1',
      text: '',
      reasoning: '先看看目录结构\n再看文件内容',
      streaming: false,
    );
    await tester.pumpWidget(wrap(const AssistantMessageRow(item: done)));
    await tester.pumpAndSettle();
    expect(find.text('思考'), findsOneWidget);
    expect(find.textContaining('先看看目录结构'), findsOneWidget); // header preview
    expect(find.textContaining('再看文件内容'), findsNothing); // collapsed body

    await tester.tap(find.text('思考'));
    await tester.pumpAndSettle();
    expect(find.textContaining('再看文件内容'), findsOneWidget);
  });

  testWidgets('思考时不显示流式光标，正文开始后才显示', (tester) async {
    const answering = AssistantChatItem(
      id: 'answer-1',
      text: '答案是 42。',
      reasoning: '',
      streaming: true,
    );
    await tester.pumpWidget(wrap(const AssistantMessageRow(item: answering)));
    await tester.pump();
    expect(find.byKey(const ValueKey('streaming-cursor')), findsOneWidget);
  });

  testWidgets('流式思考只渲染尾部，避免全文重排', (tester) async {
    final reasoning = List.generate(300, (i) => '第 $i 行').join('\n');
    await tester.pumpWidget(
      wrap(
        AssistantMessageRow(
          item: AssistantChatItem(
            id: 'long-think',
            text: '',
            reasoning: reasoning,
            streaming: true,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('第 299 行'), findsOneWidget);
    expect(find.textContaining('第 0 行'), findsNothing);
    final tail = tester
        .widgetList<Text>(find.byType(Text))
        .firstWhere((text) => text.data?.contains('第 299 行') ?? false);
    expect(tail.data!.length, lessThanOrEqualTo(600));
  });

  testWidgets('工具行展开显示参数', (tester) async {
    const item = ToolChatItem(
      callId: 'c1',
      name: 'bash',
      arguments: '{"command":"pwd","description":"查看当前目录","timeoutMs":120000}',
      status: ToolStatus.succeeded,
    );
    await tester.pumpWidget(
      wrap(const ToolMessageRow(item: item, sessionId: 's1')),
    );
    expect(find.text('运行'), findsOneWidget);
    expect(find.text('查看当前目录'), findsOneWidget);
    expect(find.text('完成'), findsNothing);
    await tester.tap(find.text('运行'));
    await tester.pumpAndSettle();
    expect(find.text('命令'), findsOneWidget);
    expect(find.text('超时 2 分'), findsOneWidget);
    expect(find.textContaining('pwd'), findsWidgets);
  });

  testWidgets('审批卡显示原因和三个动作', (tester) async {
    const request = ApprovalRequest(
      eventId: 'e1',
      sessionId: 's1',
      toolName: 'bash',
      reason: '需要执行命令',
    );
    await tester.pumpWidget(
      wrap(const ApprovalCard(sessionId: 's1', request: request)),
    );
    expect(find.text('需要你的批准'), findsOneWidget);
    expect(find.text('允许一次'), findsOneWidget);
    expect(find.text('拒绝'), findsOneWidget);
    expect(find.text('交给其他客户端'), findsOneWidget);
  });

  testWidgets('输入框空态提示与禁用发送', (tester) async {
    await tester.pumpWidget(
      wrap(
        const Composer(
          sessionId: 's1',
          running: false,
          inboxCount: 0,
          model: null,
          usage: SessionUsage.empty,
          permissionPreset: null,
          agentPreset: null,
          agentPresetLocked: false,
          defaultMode: PromptMode.queue,
        ),
      ),
    );
    expect(find.text('给 DSH 发消息…'), findsOneWidget);
    expect(find.text('选择模型'), findsNothing);
    await tester.tap(find.text('给 DSH 发消息…'));
    await tester.pumpAndSettle();
    expect(find.text('选择模型'), findsOneWidget);
  });

  testWidgets('等待首 token 时显示提示', (tester) async {
    await tester.pumpWidget(wrap(const WaitingForModelRow()));
    expect(find.text('等待模型响应…'), findsOneWidget);
  });

  testWidgets('subagent 工具行可打开子代理会话', (tester) async {
    String? opened;
    const item = ToolChatItem(
      callId: 'c1',
      name: 'subagent',
      arguments: '{}',
      status: ToolStatus.succeeded,
      resultParts: [TextPart('started subagent child-1')],
    );
    await tester.pumpWidget(
      wrap(
        ToolMessageRow(
          item: item,
          sessionId: 's1',
          onOpenSubagent: (id) => opened = id,
        ),
      ),
    );
    await tester.tap(find.byTooltip('打开子代理'));
    expect(opened, 'child-1');
  });
}
