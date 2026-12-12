import 'package:dsh_android/ui/chat/chat_entries.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

ToolChatItem tool(String id, {int? seq}) => ToolChatItem(
  callId: id,
  name: 'bash',
  arguments: '{}',
  status: ToolStatus.succeeded,
  seq: seq,
);

PresentedFile presented(
  String path, {
  int turn = 1,
  int seq = 25,
  int index = 0,
  String? description,
}) => PresentedFile(
  path: path,
  seq: seq,
  index: index,
  turn: turn,
  callId: 'call-$turn',
  description: description,
);

void main() {
  test('连续 3 个工具折叠成一组，少于 3 个保持单行', () {
    final entries = groupToolCalls([tool('a'), tool('b'), tool('c')]);
    expect(entries.single, isA<ToolGroupEntry>());
    expect((entries.single as ToolGroupEntry).tools.length, 3);

    final two = groupToolCalls([tool('a'), tool('b')]);
    expect(two.length, 2);
    expect(two.every((e) => e is ChatItemEntry), isTrue);
  });

  test('历史窗口外的孤儿 tool/result 不显示', () {
    final orphan = ToolChatItem(
      callId: 'tcall_x',
      name: 'tool',
      arguments: '',
      status: ToolStatus.succeeded,
    );
    final entries = buildChatEntries([orphan, tool('real')], const []);
    expect(entries.length, 1);
    expect((entries.single as ChatItemEntry).item, isA<ToolChatItem>());
    expect((entries.single as ChatItemEntry).item.key, 'treal');
  });

  test('非工具行会打断分组', () {
    final entries = groupToolCalls([
      tool('a'),
      tool('b'),
      const NoticeChatItem(seq: 1, kind: 'error', text: 'x'),
      tool('c'),
      tool('d'),
      tool('e'),
    ]);
    expect(entries.map((e) => e.runtimeType), [
      ChatItemEntry,
      ChatItemEntry,
      ChatItemEntry,
      ToolGroupEntry,
    ]);
  });

  test('正常结束的轮次把过程收进一行，保留最终回答', () {
    final turns = [
      TurnTrace(
        turn: 1,
        startSeq: 10,
        start: DateTime(2026, 12, 8),
        endSeq: 30,
        end: DateTime(2026, 12, 8, 0, 1),
        endReason: const TurnEndReason('completed'),
        spans: const [],
      ),
    ];
    final entries = buildChatEntries([
      UserChatItem(
        seq: 5,
        time: DateTime(2026, 12, 8),
        text: 'hi',
        images: const [],
        files: const [],
      ),
      const AssistantChatItem(id: 'a1', seq: 12, text: '', reasoning: 'think'),
      ToolChatItem(
        callId: 't1',
        name: 'bash',
        arguments: '{}',
        status: ToolStatus.succeeded,
        seq: 15,
      ),
      const AssistantChatItem(id: 'a2', seq: 20, text: 'answer', reasoning: ''),
    ], turns);
    expect(entries.length, 4);
    expect(entries[1], isA<TurnProcessEntry>());
    final process = entries[1] as TurnProcessEntry;
    expect(process.toolCalls, 1);
    expect(process.process.length, 2);
    expect((entries[2] as ChatItemEntry).item, isA<AssistantChatItem>());
    expect(
      ((entries[2] as ChatItemEntry).item as AssistantChatItem).reasoning,
      '',
    );
  });

  test('运行中的轮次不折叠', () {
    final turns = [
      TurnTrace(
        turn: 1,
        startSeq: 10,
        start: DateTime(2026, 12, 8),
        spans: const [],
      ),
    ];
    final entries = buildChatEntries([tool('a'), tool('b'), tool('c')], turns);
    expect(entries.single, isA<ToolGroupEntry>());
  });

  test('普通问答只有一段思考时不额外折叠', () {
    final turns = [
      TurnTrace(
        turn: 1,
        startSeq: 10,
        start: DateTime(2026, 12, 8),
        endSeq: 30,
        end: DateTime(2026, 12, 8, 0, 1),
        endReason: const TurnEndReason('completed'),
        spans: const [],
      ),
    ];
    final entries = buildChatEntries([
      const AssistantChatItem(id: 'a1', seq: 12, text: '', reasoning: 'think'),
      const AssistantChatItem(id: 'a2', seq: 20, text: 'answer', reasoning: ''),
    ], turns);
    expect(entries.length, 3);
    expect(entries[0], isA<ChatItemEntry>());
    expect(entries[1], isA<ChatItemEntry>());
    expect(entries[2], isA<TurnFooterEntry>());
  });

  test('用户输入与 turn start 同 seq 时也不被折叠', () {
    final turns = [
      TurnTrace(
        turn: 1,
        startSeq: 10,
        start: DateTime(2026, 12, 8),
        endSeq: 30,
        end: DateTime(2026, 12, 8, 0, 1),
        endReason: const TurnEndReason('completed'),
        spans: const [],
      ),
    ];
    final entries = buildChatEntries([
      UserChatItem(
        seq: 10,
        time: DateTime(2026, 12, 8),
        text: '请修改',
        images: const [],
        files: const [],
      ),
      const AssistantChatItem(id: 'a1', seq: 12, text: '', reasoning: 'think'),
      const ToolChatItem(
        callId: 't1',
        name: 'bash',
        arguments: '{}',
        status: ToolStatus.succeeded,
        seq: 15,
      ),
      const AssistantChatItem(id: 'a2', seq: 20, text: 'answer', reasoning: ''),
    ], turns);
    expect(entries[0], isA<ChatItemEntry>());
    expect((entries[0] as ChatItemEntry).item, isA<UserChatItem>());
    expect(entries[1], isA<TurnProcessEntry>());
    expect(entries[2], isA<ChatItemEntry>());
    expect(entries[3], isA<TurnFooterEntry>());
  });

  test('轮内插话按 seq 落在过程与最终回答之间，不被甩到结果后面', () {
    final turns = [
      TurnTrace(
        turn: 1,
        startSeq: 10,
        start: DateTime(2026, 12, 12),
        endSeq: 40,
        end: DateTime(2026, 12, 12, 0, 1),
        endReason: const TurnEndReason('completed'),
        spans: const [],
      ),
    ];
    UserChatItem user(int seq, String text) => UserChatItem(
      seq: seq,
      time: DateTime(2026, 12, 12),
      text: text,
      images: const [],
      files: const [],
    );
    final entries = buildChatEntries([
      user(5, '开始'),
      const AssistantChatItem(id: 'a1', seq: 12, text: '', reasoning: 'think'),
      ToolChatItem(
        callId: 't1',
        name: 'bash',
        arguments: '{}',
        status: ToolStatus.succeeded,
        seq: 15,
      ),
      const AssistantChatItem(
        id: 'a2',
        seq: 18,
        text: '插话前的最后一句',
        reasoning: '',
      ),
      user(20, '插话一'),
      const AssistantChatItem(id: 'a3', seq: 25, text: '', reasoning: 'think2'),
      user(35, '插话二'),
      const AssistantChatItem(id: 'a4', seq: 38, text: '最终回答', reasoning: ''),
    ], turns);

    final keys = entries.map((entry) => entry.key).toList();
    expect(keys.toSet().length, keys.length);
    expect(entries[3], isA<ChatItemEntry>());
    expect((entries[3] as ChatItemEntry).item, isA<UserChatItem>());
    expect(((entries[3] as ChatItemEntry).item as UserChatItem).text, '插话一');
    expect(entries[5], isA<ChatItemEntry>());
    expect((entries[5] as ChatItemEntry).item, isA<UserChatItem>());
    expect(((entries[5] as ChatItemEntry).item as UserChatItem).text, '插话二');
    expect(
      ((entries[6] as ChatItemEntry).item as AssistantChatItem).text,
      '最终回答',
    );
    expect((entries.last as TurnFooterEntry).answerText, '最终回答');
  });

  test('结束轮的交付文件插在最终回答之后、脚注之前', () {
    final turns = [
      TurnTrace(
        turn: 1,
        startSeq: 10,
        start: DateTime(2026, 12, 8),
        endSeq: 30,
        end: DateTime(2026, 12, 8, 0, 1),
        endReason: const TurnEndReason('completed'),
        spans: const [],
      ),
    ];
    final entries = buildChatEntries(
      [
        const AssistantChatItem(
          id: 'a1',
          seq: 12,
          text: '',
          reasoning: 'think',
        ),
        const ToolChatItem(
          callId: 't1',
          name: 'bash',
          arguments: '{}',
          status: ToolStatus.succeeded,
          seq: 15,
        ),
        const AssistantChatItem(
          id: 'a2',
          seq: 20,
          text: 'answer',
          reasoning: '',
        ),
      ],
      turns,
      presented: {
        1: [
          presented('/tmp/report.md', description: '调研报告'),
          presented('/tmp/chart.png', seq: 26, index: 1),
        ],
      },
    );
    expect(entries.map((e) => e.runtimeType), [
      TurnProcessEntry,
      ChatItemEntry,
      TurnDeliverablesEntry,
      TurnFooterEntry,
    ]);
    final card = entries[2] as TurnDeliverablesEntry;
    expect(card.turn, 1);
    expect(card.files.map((f) => f.path), ['/tmp/report.md', '/tmp/chart.png']);
  });

  test('运行中的轮先不显示交付卡，结束后才出现', () {
    final files = {
      1: [presented('/tmp/a.md')],
    };
    final running = [
      TurnTrace(
        turn: 1,
        startSeq: 10,
        start: DateTime(2026, 12, 8),
        spans: const [],
      ),
    ];
    final during = buildChatEntries(
      [tool('a', seq: 12)],
      running,
      presented: files,
    );
    expect(during.whereType<TurnDeliverablesEntry>(), isEmpty);

    final ended = [
      TurnTrace(
        turn: 1,
        startSeq: 10,
        start: DateTime(2026, 12, 8),
        endSeq: 30,
        end: DateTime(2026, 12, 8, 0, 1),
        endReason: const TurnEndReason('completed'),
        spans: const [],
      ),
    ];
    final after = buildChatEntries(
      [tool('a', seq: 12)],
      ended,
      presented: files,
    );
    expect(after.map((e) => e.runtimeType), [
      TurnProcessEntry,
      TurnDeliverablesEntry,
      TurnFooterEntry,
    ]);
  });

  test('被中止的轮不折叠，但仍在最后一行之后挂交付卡', () {
    final turns = [
      TurnTrace(
        turn: 2,
        startSeq: 40,
        start: DateTime(2026, 12, 8),
        endSeq: 60,
        end: DateTime(2026, 12, 8, 0, 1),
        endReason: const TurnEndReason('aborted'),
        spans: const [],
      ),
    ];
    final entries = buildChatEntries(
      const [AssistantChatItem(id: 'a1', seq: 42, text: '已中断', reasoning: '')],
      turns,
      presented: {
        2: [presented('/tmp/a.md', turn: 2)],
      },
    );
    expect(entries.map((e) => e.runtimeType), [
      ChatItemEntry,
      TurnDeliverablesEntry,
    ]);
  });
}
