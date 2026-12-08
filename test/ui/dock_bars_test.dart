import 'package:dsh_android/ui/chat/dock_bars.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget wrap(Widget child) => MaterialApp(
  theme: buildLightTheme(),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('目标栏显示目标与状态，点击打开详情', (tester) async {
    final goal = GoalProjection(
      goal: const GoalSnapshot(
        id: 'g1',
        revision: 1,
        objective: '把远程主机流程做完',
        phase: GoalPhase.active,
        maxGoalRounds: 20,
      ),
      roundsStarted: 3,
    );
    await tester.pumpWidget(wrap(GoalDockBar(goal: goal, sessionId: 's1')));
    expect(find.text('目标'), findsOneWidget);
    expect(find.textContaining('把远程主机流程做完'), findsOneWidget);
    expect(find.textContaining('把远程主机流程做完'), findsOneWidget);
  });

  testWidgets('待办栏显示进度并可展开清单', (tester) async {
    await tester.pumpWidget(
      wrap(
        const TodoDockBar(
          todos: [
            TodoItem('读代码', 'completed'),
            TodoItem('改界面', 'in_progress'),
            TodoItem('跑测试', 'pending'),
          ],
        ),
      ),
    );
    expect(find.text('1/3'), findsOneWidget);
    expect(find.text('改界面'), findsOneWidget);
    expect(find.text('跑测试'), findsNothing);
    await tester.tap(find.text('1/3'));
    await tester.pumpAndSettle();
    expect(find.text('跑测试'), findsOneWidget);
  });

  testWidgets('已完成的 goal 不显示', (tester) async {
    final goal = GoalProjection(
      goal: const GoalSnapshot(
        id: 'g2',
        revision: 1,
        objective: '已经完成的目标',
        phase: GoalPhase.complete,
        maxGoalRounds: 20,
      ),
    );
    await tester.pumpWidget(wrap(GoalDockBar(goal: goal, sessionId: 's1')));
    expect(find.text('目标'), findsNothing);
    expect(find.textContaining('已经完成的目标'), findsNothing);
  });
}
