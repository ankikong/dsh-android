import 'package:dsh_android/state/sessions.dart';
import 'package:dsh_android/ui/chat/subagent_tree.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

SessionSummary session(String id, {String? parent}) => SessionSummary(
  sessionId: id,
  updatedAt: DateTime(2026, 12, 8),
  running: false,
  blank: false,
  agentAvailable: true,
  parentSessionId: parent,
  origin: parent == null ? null : 'subagent',
);

void main() {
  test('从子代理回溯到顶层 root', () {
    final state = SessionsState(
      all: [
        session('root'),
        session('child', parent: 'root'),
        session('grand', parent: 'child'),
      ],
    );
    expect(subagentRootId(state, 'grand'), 'root');
    expect(hasSubagentTree(state, 'root'), isTrue);
  });
}
