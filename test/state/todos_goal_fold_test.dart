import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 9);

  test('todo/write 立即生效，turn/start 清空；快照投影不能当实时源', () {
    final transcript = ChatTranscript();
    expect(transcript.todos, isNull);

    transcript.apply(
      TodoWriteEvent(
        1,
        now,
        const {},
        todos: const [
          TodoItem('读代码', 'completed'),
          TodoItem('改界面', 'in_progress'),
          TodoItem('跑测试', 'pending'),
        ],
      ),
    );
    expect(transcript.todos?.map((todo) => todo.status), [
      'completed',
      'in_progress',
      'pending',
    ]);
    // 快照投影只在 snapshot 时更新；跟着事件走的是 transcript.todos。
    expect(transcript.projections.todos, isNull);

    final started = TurnStartedEvent(2, now, const {}, turn: 2);
    transcript.apply(started);
    expect(transcript.todos, isNull);
  });

  test('goal/change 立即生效，clear 后清空', () {
    final transcript = ChatTranscript();
    expect(transcript.goal, isNull);

    transcript.apply(
      UnknownEvent(1, now, 'goal/change', const {
        'goal': {
          'id': 'g1',
          'revision': 1,
          'objective': '把远程主机流程做完',
          'phase': 'active',
          'maxGoalRounds': 20,
        },
        'roundsStarted': 2,
      }),
    );
    expect(transcript.goal?.goal.id, 'g1');
    expect(transcript.goal?.roundsStarted, 2);

    transcript.apply(
      UnknownEvent(2, now, 'goal/change', const {'operation': 'clear'}),
    );
    expect(transcript.goal, isNull);
  });
}
