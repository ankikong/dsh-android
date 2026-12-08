import 'package:dsh_client/dsh_client.dart';

/// One visible row before pending prompts/approvals/questions are appended.
sealed class ChatEntry {
  const ChatEntry();
  String get key;
}

final class ChatItemEntry extends ChatEntry {
  const ChatItemEntry(this.item);
  final ChatItem item;
  @override
  String get key => item.key;
}

/// Consecutive tool calls, folded into one summary row like dsh-Go's drawer
/// chat list (`ToolGroupRow`). dsh-Go folds at 3; below that each call keeps
/// its own row.
final class ToolGroupEntry extends ChatEntry {
  const ToolGroupEntry(this.tools);
  final List<ToolChatItem> tools;
  @override
  String get key => 'tg${tools.first.key}';
}

/// 一轮正常结束后，思考、工具和中间消息收进一行摘要；最终回答留在外面。
/// 对齐 dsh-Go 的 `TurnProcessRow` / 官方 Web 的 foldCompletedTurns。
final class TurnProcessEntry extends ChatEntry {
  const TurnProcessEntry({
    required this.startSeq,
    required this.process,
    required this.toolCalls,
    required this.messages,
  });

  final int startSeq;
  final List<ChatEntry> process;
  final int toolCalls;
  final int messages;

  int get thoughts => process
      .whereType<ChatItemEntry>()
      .where(
        (e) =>
            e.item is AssistantChatItem &&
            (e.item as AssistantChatItem).reasoning.trim().isNotEmpty,
      )
      .length;

  @override
  String get key => 'tp$startSeq';
}

/// 最终回答下面的一行：步数、耗时和操作菜单。
final class TurnFooterEntry extends ChatEntry {
  const TurnFooterEntry({required this.trace, required this.answerText});

  final TurnTrace trace;
  final String answerText;

  @override
  String get key => 'ft${trace.startSeq}';
}

const toolGroupThreshold = 3;

/// Groups only strictly consecutive tool items. Assistant text, notices and
/// user messages break a run.
List<ChatEntry> groupToolCalls(
  List<ChatItem> items, {
  int threshold = toolGroupThreshold,
}) {
  final entries = <ChatEntry>[];
  var run = <ToolChatItem>[];
  void flush() {
    if (run.isEmpty) return;
    if (run.length >= threshold) {
      entries.add(ToolGroupEntry(List.unmodifiable(run)));
    } else {
      entries.addAll(run.map(ChatItemEntry.new));
    }
    run = <ToolChatItem>[];
  }

  for (final item in items) {
    if (item is ToolChatItem) {
      run.add(item);
    } else {
      flush();
      entries.add(ChatItemEntry(item));
    }
  }
  flush();
  return entries;
}

/// 把完整历史里「正常结束」的轮次折成 [TurnProcessEntry]；运行中、被中止、
/// 出错的轮保持原样，停在哪一步要一眼看得到。没有加载到轮次信息时全量保留。
/// A `tool/result` whose `tool/call` fell outside the loaded history window:
/// dsh_client names the placeholder `tool` with empty arguments. It is not a
/// call the person can inspect, and a long session can collect dozens of them.
bool isOrphanToolResult(ToolChatItem item) =>
    (item.name == 'tool' || item.name.isEmpty) &&
    item.arguments.trim().isEmpty &&
    item.pendingApproval == null;

List<ChatEntry> buildChatEntries(List<ChatItem> items, List<TurnTrace> turns) {
  items = [
    for (final item in items)
      if (item is! ToolChatItem || !isOrphanToolResult(item)) item,
  ];
  final foldable = [
    for (final turn in turns)
      if (turn.endSeq != null && turn.endReason?.kind == 'completed') turn,
  ];
  if (foldable.isEmpty) return groupToolCalls(items);

  TurnTrace? turnFor(int? seq) {
    if (seq == null) return null;
    for (final turn in foldable) {
      if (seq >= turn.startSeq && seq <= turn.endSeq!) return turn;
    }
    return null;
  }

  final byTurn = <TurnTrace, List<ChatItem>>{};
  for (final item in items) {
    if (item is UserChatItem) continue;
    final turn = turnFor(_seqOf(item));
    if (turn == null) continue;
    (byTurn[turn] ??= []).add(item);
  }

  final emitted = <TurnTrace>{};
  final entries = <ChatEntry>[];
  for (final item in items) {
    // 用户输入永远不折进过程，哪怕它的 seq 正好等于 turn/start。
    if (item is UserChatItem) {
      entries.add(ChatItemEntry(item));
      continue;
    }
    final turn = turnFor(_seqOf(item));
    if (turn == null) {
      entries.add(ChatItemEntry(item));
      continue;
    }
    if (!emitted.add(turn)) continue;
    final members = byTurn[turn]!;
    AssistantChatItem? answer;
    for (final member in members.reversed) {
      if (member is AssistantChatItem && member.text.trim().isNotEmpty) {
        answer = member;
        break;
      }
    }
    var processRaw = [
      for (final member in members)
        if (!identical(member, answer)) member,
    ];
    // 最终回答自己的思考也属于「中间过程」；回答正文留在折叠外。
    if (answer != null && answer.reasoning.trim().isNotEmpty) {
      processRaw = [
        ...processRaw,
        AssistantChatItem(
          id: '${answer.id}-thinking',
          rowKey: answer.rowKey,
          seq: answer.seq,
          time: answer.time,
          text: '',
          reasoning: answer.reasoning,
          streaming: answer.streaming,
          interrupted: answer.interrupted,
          isFinalAnswer: false,
          screenLine: answer.screenLine,
          usage: answer.usage,
          model: answer.model,
        ),
      ];
      answer = AssistantChatItem(
        id: answer.id,
        rowKey: answer.rowKey,
        seq: answer.seq,
        time: answer.time,
        text: answer.text,
        reasoning: '',
        streaming: answer.streaming,
        interrupted: answer.interrupted,
        isFinalAnswer: answer.isFinalAnswer,
        screenLine: answer.screenLine,
        usage: answer.usage,
        model: answer.model,
      );
    }
    final toolCalls = processRaw.whereType<ToolChatItem>().length;
    final messages = processRaw
        .whereType<AssistantChatItem>()
        .where((item) => item.text.trim().isNotEmpty)
        .length;
    // 普通问答：只有一条思考（或什么都没有），不额外套一层。
    if (toolCalls == 0 && messages == 0 && processRaw.length <= 1) {
      for (final member in members) {
        entries.add(ChatItemEntry(member));
      }
      entries.add(TurnFooterEntry(trace: turn, answerText: answer?.text ?? ''));
      continue;
    }
    entries.add(
      TurnProcessEntry(
        startSeq: turn.startSeq,
        process: groupToolCalls(processRaw),
        toolCalls: toolCalls,
        messages: messages,
      ),
    );
    if (answer != null) entries.add(ChatItemEntry(answer));
    entries.add(TurnFooterEntry(trace: turn, answerText: answer?.text ?? ''));
  }
  return entries;
}

int? _seqOf(ChatItem item) => switch (item) {
  UserChatItem(:final seq) => seq,
  AssistantChatItem(:final seq) => seq,
  ToolChatItem(:final seq) => seq,
  NoticeChatItem(:final seq) => seq,
};
