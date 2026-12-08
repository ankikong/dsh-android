import 'package:dsh_android/state/chat.dart';
import 'package:dsh_android/ui/chat/dock_bars.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('待办历史页按时间展示每次写入', (tester) async {
    final entries = [
      TodoHistoryEntry(
        seq: 1,
        time: DateTime(2026, 12, 8, 10, 30),
        todos: const [TodoItem('先读代码', 'completed')],
      ),
      TodoHistoryEntry(
        seq: 2,
        time: DateTime(2026, 12, 8, 11, 5),
        todos: const [
          TodoItem('先读代码', 'completed'),
          TodoItem('改界面', 'in_progress'),
        ],
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: TodoHistoryPage(entries: entries),
      ),
    );
    expect(find.text('待办历史'), findsOneWidget);
    expect(find.textContaining('1/2'), findsOneWidget);
    expect(find.text('改界面'), findsOneWidget);
    expect(find.text('先读代码'), findsNWidgets(2));
  });
}
