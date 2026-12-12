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
    this.cutSeq,
  });

  final int startSeq;
  final List<ChatEntry> process;
  final int toolCalls;
  final int messages;

  /// 这一片结束在哪条插话（用户消息的 seq）；一轮的最后一片为 null。
  /// 同一轮的多个片靠它区分 key，收起状态互不相串。
  final int? cutSeq;

  int get thoughts => process
      .whereType<ChatItemEntry>()
      .where(
        (e) =>
            e.item is AssistantChatItem &&
            (e.item as AssistantChatItem).reasoning.trim().isNotEmpty,
      )
      .length;

  @override
  String get key => switch (cutSeq) {
    final seq? => 'tp$startSeq@$seq',
    null => 'tp$startSeq',
  };
}

/// 最终回答下面的一行：步数、耗时和操作菜单。
final class TurnFooterEntry extends ChatEntry {
  const TurnFooterEntry({required this.trace, required this.answerText});

  final TurnTrace trace;
  final String answerText;

  @override
  String get key => 'ft${trace.startSeq}';
}

/// 一轮结束时 `present` 声明的交付文件；默认折叠，展开后逐个打开预览。
///
/// 只在 turn 结束（有 `turn/end`）后出现，和官方 Web 的回合尾部一致；
/// 运行中的轮先不占位，避免文件列表在最终回答前反复移位。
final class TurnDeliverablesEntry extends ChatEntry {
  const TurnDeliverablesEntry({required this.turn, required this.files});

  final int turn;
  final List<PresentedFile> files;

  @override
  String get key => 'dl$turn';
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

List<ChatEntry> buildChatEntries(
  List<ChatItem> items,
  List<TurnTrace> turns, {
  Map<int, List<PresentedFile>> presented = const {},
}) {
  items = [
    for (final item in items)
      if (item is! ToolChatItem || !isOrphanToolResult(item)) item,
  ];
  final foldable = [
    for (final turn in turns)
      if (turn.endSeq != null && turn.endReason?.kind == 'completed') turn,
  ];
  if (foldable.isEmpty) {
    return _withDeliverables(groupToolCalls(items), turns, presented);
  }

  TurnTrace? turnFor(int? seq) {
    if (seq == null) return null;
    for (final turn in foldable) {
      if (seq >= turn.startSeq && seq <= turn.endSeq!) return turn;
    }
    return null;
  }

  final entries = <ChatEntry>[];
  var index = 0;
  while (index < items.length) {
    final item = items[index];
    // 用户输入永远不折进过程，哪怕它的 seq 正好等于 turn/start。
    if (item is UserChatItem) {
      entries.add(ChatItemEntry(item));
      index++;
      continue;
    }
    final turn = turnFor(_seqOf(item));
    if (turn == null) {
      entries.add(ChatItemEntry(item));
      index++;
      continue;
    }
    // 一轮可能被「运行中插话」切成多片：把整轮 items 一次取完，再按用户消息切片，
    // 这样插话会落在它原本的 seq 位置，而不是被整轮折叠块甩到结果后面。
    final members = <ChatItem>[];
    while (index < items.length) {
      final candidate = items[index];
      final seq = _seqOf(candidate);
      if (seq == null || seq > turn.endSeq! || turnFor(seq) != turn) break;
      members.add(candidate);
      index++;
    }
    entries.addAll(_foldTurn(turn, members));
  }
  return _withDeliverables(entries, turns, presented);
}

/// 折叠一轮；轮内若有插话，按插话把过程切成多片，每片独立折叠，插话原样夹在中间。
List<ChatEntry> _foldTurn(TurnTrace turn, List<ChatItem> members) {
  final pieces = <List<ChatItem>>[[]];
  final cuts = <UserChatItem>[];
  for (final item in members) {
    if (item is UserChatItem) {
      cuts.add(item);
      pieces.add([]);
    } else {
      pieces.last.add(item);
    }
  }
  final entries = <ChatEntry>[];
  for (var i = 0; i < pieces.length; i++) {
    final last = i == pieces.length - 1;
    final answer = _lastAnswer(pieces[i]);
    entries.addAll(
      _foldPiece(turn, pieces[i], answer, cutSeq: last ? null : cuts[i].seq),
    );
    if (!last) entries.add(ChatItemEntry(cuts[i]));
  }
  entries.add(
    TurnFooterEntry(
      trace: turn,
      answerText: _lastAnswer(pieces.last)?.text ?? '',
    ),
  );
  return entries;
}

AssistantChatItem? _lastAnswer(List<ChatItem> members) {
  for (final member in members.reversed) {
    if (member is AssistantChatItem && member.text.trim().isNotEmpty) {
      return member;
    }
  }
  return null;
}

List<ChatEntry> _foldPiece(
  TurnTrace turn,
  List<ChatItem> members,
  AssistantChatItem? answer, {
  required int? cutSeq,
}) {
  if (members.isEmpty) return const [];
  var processRaw = [
    for (final member in members)
      if (!identical(member, answer)) member,
  ];
  final toolCalls = processRaw.whereType<ToolChatItem>().length;
  final messages = processRaw
      .whereType<AssistantChatItem>()
      .where((item) => item.text.trim().isNotEmpty)
      .length;
  // 普通问答：只有一条思考（或什么都没有），不额外套一层。
  if (toolCalls == 0 && messages == 0 && processRaw.length <= 1) {
    return [for (final member in members) ChatItemEntry(member)];
  }
  var reply = answer;
  // 最终回答自己的思考也属于「中间过程」；回答正文留在折叠外。
  if (reply != null && reply.reasoning.trim().isNotEmpty) {
    processRaw = [
      ...processRaw,
      AssistantChatItem(
        id: '${reply.id}-thinking',
        rowKey: reply.rowKey,
        seq: reply.seq,
        time: reply.time,
        text: '',
        reasoning: reply.reasoning,
        streaming: reply.streaming,
        interrupted: reply.interrupted,
        isFinalAnswer: false,
        screenLine: reply.screenLine,
        usage: reply.usage,
        model: reply.model,
      ),
    ];
    reply = AssistantChatItem(
      id: reply.id,
      rowKey: reply.rowKey,
      seq: reply.seq,
      time: reply.time,
      text: reply.text,
      reasoning: '',
      streaming: reply.streaming,
      interrupted: reply.interrupted,
      isFinalAnswer: reply.isFinalAnswer,
      screenLine: reply.screenLine,
      usage: reply.usage,
      model: reply.model,
    );
  }
  return [
    TurnProcessEntry(
      startSeq: turn.startSeq,
      cutSeq: cutSeq,
      process: groupToolCalls(processRaw),
      toolCalls: toolCalls,
      messages: messages,
    ),
    if (reply != null) ChatItemEntry(reply),
  ];
}

/// 把每个结束轮的交付文件卡挂在这一轮最后：有脚注就放在脚注前（脚注仍是
/// 回合最后一行的视觉节奏），没有脚注（被中止/出错的轮）就接在最后一条
/// 可见行之后。运行中的轮不出现，等 `turn/end` 到了再补。
List<ChatEntry> _withDeliverables(
  List<ChatEntry> entries,
  List<TurnTrace> turns,
  Map<int, List<PresentedFile>> presented,
) {
  if (presented.isEmpty) return entries;
  final out = List<ChatEntry>.of(entries);
  for (final turn in turns) {
    final files = presented[turn.turn];
    final endSeq = turn.endSeq;
    if (files == null || files.isEmpty || endSeq == null) continue;
    var at = -1;
    for (var i = 0; i < out.length; i++) {
      final entry = out[i];
      if (entry is TurnFooterEntry && entry.trace.turn == turn.turn) {
        at = i;
        break;
      }
    }
    if (at < 0) {
      for (var i = out.length - 1; i >= 0; i--) {
        final seq = _entryLastSeq(out[i]);
        if (seq == null || seq < turn.startSeq || seq > endSeq) continue;
        at = i + 1;
        break;
      }
    }
    if (at < 0) continue;
    out.insert(at, TurnDeliverablesEntry(turn: turn.turn, files: files));
  }
  return out;
}

/// 一条顶层条目覆盖的最后事件 seq；交付卡和脚注不参与轮次范围扫描。
int? _entryLastSeq(ChatEntry entry) => switch (entry) {
  ChatItemEntry(:final item) => _seqOf(item),
  ToolGroupEntry(:final tools) => tools.last.seq,
  TurnProcessEntry(:final process) => _lastSeqOf(process),
  TurnFooterEntry(:final trace) => trace.endSeq,
  TurnDeliverablesEntry() => null,
};

int? _lastSeqOf(List<ChatEntry> entries) {
  int? last;
  for (final entry in entries) {
    final seq = _entryLastSeq(entry);
    if (seq != null && (last == null || seq > last)) last = seq;
  }
  return last;
}

int? _seqOf(ChatItem item) => switch (item) {
  UserChatItem(:final seq) => seq,
  AssistantChatItem(:final seq) => seq,
  ToolChatItem(:final seq) => seq,
  NoticeChatItem(:final seq) => seq,
};
