import 'package:dsh_android/ui/chat/chat_entries.dart';
import 'package:dsh_android/ui/chat/turn_footer.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

TurnTrace trace({int steps = 0, Duration? duration}) => TurnTrace(
  turn: 1,
  startSeq: 10,
  start: DateTime(2026, 12, 8),
  endSeq: 30,
  end: DateTime(2026, 12, 8).add(duration ?? Duration.zero),
  endReason: const TurnEndReason('completed'),
  spans: [
    for (var i = 0; i < steps; i++)
      TraceSpan(
        kind: TraceKind.model,
        step: i,
        seq: 10 + i,
        start: DateTime(2026, 12, 8),
        end: DateTime(2026, 12, 8).add(const Duration(seconds: 1)),
      ),
  ],
);

void main() {
  testWidgets('最终回答下方显示步数/耗时和复制菜单', (tester) async {
    final entry = TurnFooterEntry(
      trace: trace(steps: 3, duration: const Duration(seconds: 47)),
      answerText: '最终回答',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(body: TurnFooterMessageRow(entry: entry)),
      ),
    );
    expect(find.text('3 步 · 47 秒'), findsOneWidget);
    await tester.tap(find.byIcon(AppIcons.more));
    await tester.pumpAndSettle();
    expect(find.text('复制回答'), findsOneWidget);
    expect(find.text('选择文本复制'), findsOneWidget);
  });
}
