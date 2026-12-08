import 'package:dsh_android/ui/chat/chat_entries.dart';
import 'package:dsh_android/ui/chat/tool_group.dart';
import 'package:dsh_android/ui/chat/turn_process.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ToolChatItem tool(String id) => ToolChatItem(
  callId: id,
  name: 'bash',
  arguments: '{"command":"echo $id"}',
  status: ToolStatus.succeeded,
);

Widget wrap(Widget child) => MaterialApp(
  theme: buildLightTheme(),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('一组工具只显示一行摘要，展开后显示每一条', (tester) async {
    await tester.pumpWidget(
      wrap(
        ToolGroupMessageRow(
          tools: [tool('a'), tool('b'), tool('c')],
          sessionId: 's1',
        ),
      ),
    );
    expect(find.text('工具调用 · 3'), findsOneWidget);
    expect(find.text('完成'), findsOneWidget);
    expect(find.text('运行'), findsNothing);

    await tester.tap(find.text('工具调用 · 3'));
    await tester.pumpAndSettle();
    expect(find.text('运行'), findsNWidgets(3));
  });

  testWidgets('已完成轮次显示摘要，展开显示过程', (tester) async {
    final entry = TurnProcessEntry(
      startSeq: 10,
      toolCalls: 13,
      messages: 2,
      process: const [
        ChatItemEntry(
          AssistantChatItem(id: 'a', seq: 12, text: '', reasoning: '想一下'),
        ),
      ],
    );
    await tester.pumpWidget(
      wrap(
        TurnProcessMessageRow(entry: entry, builder: (_) => const Text('过程内容')),
      ),
    );
    expect(find.text('已完成 · 13 次工具调用 · 2 条消息'), findsOneWidget);
    expect(find.text('过程内容'), findsNothing);
    await tester.tap(find.text('已完成 · 13 次工具调用 · 2 条消息'));
    await tester.pumpAndSettle();
    expect(find.text('过程内容'), findsOneWidget);
  });
}
