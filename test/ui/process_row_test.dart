import 'package:dsh_android/ui/chat/chat_entries.dart';
import 'package:dsh_android/ui/chat/message_rows.dart';
import 'package:dsh_android/ui/chat/tool_group.dart';
import 'package:dsh_android/ui/chat/turn_process.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ToolChatItem bash(String id) => ToolChatItem(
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
  testWidgets('思考、运行、工具组、整轮折叠的标签落在同一列', (tester) async {
    await tester.pumpWidget(
      wrap(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AssistantMessageRow(
              item: AssistantChatItem(
                id: 'think',
                text: '',
                reasoning: '先看目录\n再看文件',
              ),
            ),
            ToolMessageRow(item: bash('t1'), sessionId: 's1'),
            ToolGroupMessageRow(
              tools: [bash('t2'), bash('t3'), bash('t4')],
              sessionId: 's1',
            ),
            TurnProcessMessageRow(
              entry: const TurnProcessEntry(
                startSeq: 10,
                toolCalls: 1,
                messages: 0,
                process: [],
              ),
              builder: (_) => const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final labels = ['思考', '运行', '工具调用 · 3', '已完成 · 1 次工具调用'];
    final lefts = [
      for (final label in labels) tester.getTopLeft(find.text(label)).dx,
    ];
    expect(
      lefts,
      everyElement(moreOrLessEquals(AppProcessRow.textInset, epsilon: 0.01)),
      reason: '图标大小不同不该再把标签挤开: $lefts',
    );

    // 箭头贴行尾：圆形展开键在每行最后，右缘落在同一竖线。
    final chevrons = find.byIcon(AppIcons.expand);
    expect(chevrons, findsNWidgets(4));
    final rights = [
      for (var i = 0; i < 4; i++) tester.getTopRight(chevrons.at(i)).dx,
    ];
    final width = tester.getSize(find.byType(Scaffold)).width;
    expect(
      rights,
      everyElement(
        moreOrLessEquals(width - AppProcessRow.bleed, epsilon: 0.01),
      ),
    );
  });

  testWidgets('思考行收起时细节单行省略，箭头仍在行尾', (tester) async {
    final reasoning = '先看目录结构 ${'很长的思考内容 ' * 20}\n第二行';
    await tester.pumpWidget(
      wrap(
        AssistantMessageRow(
          item: AssistantChatItem(
            id: 'long-think',
            text: '',
            reasoning: reasoning,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final preview = tester.widget<Text>(find.textContaining('先看目录结构').first);
    expect(preview.maxLines, 1);
    expect(preview.overflow, TextOverflow.ellipsis);
    expect(
      tester.getTopRight(find.byIcon(AppIcons.expand)).dx,
      tester.getSize(find.byType(Scaffold)).width - AppProcessRow.bleed,
    );
  });
}
