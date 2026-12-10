import 'dart:async';
import 'dart:math';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection.dart';
import 'usage.dart';

/// 一条还没被 Host 回显的本地消息（乐观气泡）。
class PendingPrompt {
  const PendingPrompt({
    required this.requestId,
    required this.text,
    required this.time,
    required this.mode,
    this.fileNames = const [],
    this.sending = true,
  });

  final String requestId;
  final String text;
  final DateTime time;
  final PromptMode mode;
  final List<String> fileNames;
  final bool sending;
}

class TodoHistoryEntry {
  const TodoHistoryEntry({
    required this.seq,
    required this.time,
    required this.todos,
  });

  final int seq;
  final DateTime time;
  final List<TodoItem> todos;
}

/// 聊天页的只读快照。每次事件后整体替换，UI 不直接改。
class ChatSnapshot {
  const ChatSnapshot({
    this.items = const [],
    this.approvals = const {},
    this.questions = const {},
    this.pending = const [],
    this.running = false,
    this.loading = true,
    this.hasMore = false,
    this.title,
    this.error,
    this.connectionState,
    this.inbox = const [],
    this.model,
    this.agentPreset,
    this.turns = const [],
    this.usage = SessionUsage.empty,
    this.permissionPreset,
    this.waitingForFirstToken = false,
    this.goal,
    this.todos,
    this.todoHistory = const [],
    this.presentedByTurn = const {},
  });

  final List<ChatItem> items;
  final Map<String, ApprovalRequest> approvals;
  final Map<String, UserQuestionRequest> questions;
  final List<PendingPrompt> pending;
  final bool running;
  final bool loading;
  final bool hasMore;
  final String? title;
  final Object? error;
  final DshConnectionState? connectionState;
  final List<QueuedPrompt> inbox;
  final ModelSelection? model;
  final String? agentPreset;
  final List<TurnTrace> turns;
  final SessionUsage usage;
  final String? permissionPreset;
  final bool waitingForFirstToken;
  final GoalProjection? goal;
  final List<TodoItem>? todos;
  final List<TodoHistoryEntry> todoHistory;

  /// `present` 声明的交付文件，按 turn 号分组；同一轮同路径只留最新声明。
  final Map<int, List<PresentedFile>> presentedByTurn;

  bool get busy => running || pending.any((p) => p.sending);

  ChatSnapshot copyWith({Object? error, bool clearError = false}) =>
      ChatSnapshot(
        items: items,
        approvals: approvals,
        questions: questions,
        pending: pending,
        running: running,
        loading: loading,
        hasMore: hasMore,
        title: title,
        error: clearError ? null : (error ?? this.error),
        connectionState: connectionState,
        inbox: inbox,
        model: model,
        agentPreset: agentPreset,
        turns: turns,
        usage: usage,
        permissionPreset: permissionPreset,
        waitingForFirstToken: waitingForFirstToken,
        goal: goal,
        todos: todos,
        todoHistory: todoHistory,
        presentedByTurn: presentedByTurn,
      );
}

/// 单会话转录：`client.watch` → [ChatTranscript] → 不可变快照。
///
/// 生命周期跟随页面（autoDispose.family）；只读事件与发送都走同一个 client。
class ChatController extends Notifier<ChatSnapshot> {
  ChatController(this.sessionId);

  final String sessionId;

  late ChatTranscript _transcript;
  StreamSubscription<DshEvent>? _sub;
  StreamSubscription<SessionControlUpdate>? _controlSub;
  Timer? _flush;
  bool _loadingOlder = false;
  bool _publishScheduled = false;
  final _pending = <PendingPrompt>[];
  final _liveUsage = LiveUsageProjections();
  DshConnectionState? _connectionState;
  Object? _watchError;
  ModelSelection? _modelOverride;

  @override
  ChatSnapshot build() {
    final conn = ref.watch(connectionProvider).value;
    _transcript = ChatTranscript();
    _pending.clear();
    _liveUsage.clear();
    _connectionState = null;
    _watchError = null;
    _modelOverride = null;
    ref.onDispose(() {
      _flush?.cancel();
      unawaited(_sub?.cancel());
      unawaited(_controlSub?.cancel());
    });
    if (conn == null) {
      _watchError = '未连接主机';
      return const ChatSnapshot(loading: false, error: '未连接主机');
    }
    _sub = conn.client
        .watch(sessionId, options: const WatchOptions(maxMessages: 500))
        .listen(
          _onEvent,
          onError: (Object error, StackTrace _) {
            _watchError = error;
            _schedulePublish();
          },
          onDone: () => _schedulePublish(),
        );
    // 快照只在订阅时给一次投影，之后用量只从 `session/control` 增量帧来。
    _controlSub = conn.client.watchSessionControl().listen(
      _onControl,
      onError: (Object _) {
        // 用量是辅助信息：控制流断开时圆环停在快照值，不影响收发。
      },
    );
    return const ChatSnapshot();
  }

  DshClient? get _client => ref.read(connectionProvider).value?.client;

  void _onControl(SessionControlUpdate update) {
    switch (update) {
      case SessionControlBaseline(:final projections):
        final baseline = projections[sessionId];
        if (baseline == null) return;
        _liveUsage.applyBaseline(baseline);
        _schedulePublish();
      case SessionControlProjection(
        sessionId: final id,
        :final key,
        :final value,
        :final seq,
      ):
        if (id != sessionId) return;
        if (!_liveUsage.applyFrame(key, value, seq)) return;
        _schedulePublish();
    }
  }

  void _onEvent(DshEvent event) {
    try {
      _transcript.apply(event);
      if (event is ConnectionStateEvent) _connectionState = event.state;
      _schedulePublish();
    } catch (e) {
      _watchError = e;
      _schedulePublish();
    }
  }

  void _schedulePublish() {
    if (_publishScheduled) return;
    _publishScheduled = true;
    _flush?.cancel();
    _flush = Timer(const Duration(milliseconds: 32), () {
      _publishScheduled = false;
      if (!ref.mounted) return;
      _publish();
    });
  }

  void _publish() {
    if (!ref.mounted) return;
    final items = _transcript.items;
    final echoed = <String>{
      for (final item in items)
        if (item is UserChatItem && item.requestId != null) item.requestId!,
    };
    _pending.removeWhere((p) => echoed.contains(p.requestId));
    state = ChatSnapshot(
      items: items,
      approvals: _transcript.pendingApprovals,
      questions: _transcript.pendingQuestions,
      pending: List.unmodifiable(_pending),
      running: _transcript.running,
      loading:
          _transcript.header == null &&
          _transcript.cursor < 0 &&
          _watchError == null,
      hasMore: _transcript.hasMoreHistory,
      title: _transcript.title,
      error: _watchError,
      connectionState: _connectionState ?? _transcript.connectionState,
      inbox: _transcript.inbox,
      model: _modelOverride ?? _transcript.projections.nextModel,
      agentPreset: _transcript.projections.agentPreset,
      turns: _transcript.turns,
      usage: SessionUsage.fromValues(
        _liveUsage.valuesOver(_transcript.projections),
      ),
      permissionPreset: _transcript.projections.permissionPreset,
      waitingForFirstToken: _transcript.waitingForFirstToken,
      goal: _transcript.goal,
      todos: _transcript.todos,
      todoHistory: [
        for (final event in _transcript.events.whereType<TodoWriteEvent>())
          TodoHistoryEntry(
            seq: event.seq,
            time: event.time,
            todos: event.todos,
          ),
      ],
      presentedByTurn: presentedByTurn(_transcript.events),
    );
  }

  /// 发送一条消息。附件先由调用方上传成 receipt；本方法只负责 prompt。
  Future<void> send({
    required String text,
    List<PromptImage> images = const [],
    List<String> receiptIds = const [],
    List<String> fileNames = const [],
    PromptMode mode = PromptMode.queue,
  }) async {
    final client = _client;
    if (client == null) throw StateError('未连接主机');
    final trimmed = text.trim();
    if (trimmed.isEmpty && images.isEmpty && receiptIds.isEmpty) return;
    final id = _uuidV4();
    _pending.add(
      PendingPrompt(
        requestId: id,
        text: trimmed,
        time: DateTime.now(),
        mode: mode,
        fileNames: fileNames,
        sending: true,
      ),
    );
    _schedulePublish();
    try {
      await client.prompt(
        sessionId,
        trimmed,
        images: images,
        fileReceiptIds: receiptIds,
        requestId: id,
        mode: mode,
      );
    } catch (e) {
      _pending.removeWhere((p) => p.requestId == id);
      _watchError = '发送失败：${_shortError(e)}';
      _schedulePublish();
      rethrow;
    }
  }

  Future<FileReceipt> uploadAttachment(List<int> bytes, String name) async {
    final client = _client;
    if (client == null) throw StateError('未连接主机');
    return client.uploadFile(sessionId, bytes, name: name);
  }

  GoalSnapshot? get goal => _transcript.goal?.goal;

  Future<void> editGoal(String objective) async {
    final client = _client;
    final goal = this.goal;
    if (client == null || goal == null) throw StateError('当前没有目标');
    await client.editGoal(sessionId, goal.ref, objective: objective);
  }

  Future<void> pauseGoal() async {
    final client = _client;
    final goal = this.goal;
    if (client == null || goal == null) throw StateError('当前没有目标');
    await client.pauseGoal(sessionId, goal.ref);
  }

  Future<void> resumeGoal() async {
    final client = _client;
    final goal = this.goal;
    if (client == null || goal == null) throw StateError('当前没有目标');
    await client.resumeGoal(sessionId, goal.ref);
  }

  Future<void> clearGoal() async {
    final client = _client;
    final goal = this.goal;
    if (client == null || goal == null) throw StateError('当前没有目标');
    await client.clearGoal(sessionId, goal.ref);
  }

  Future<void> setPermissionPreset(String preset) async {
    final client = _client;
    if (client == null) throw StateError('未连接主机');
    await client.setPermissionPreset(sessionId, preset);
  }

  Future<CommandResult> executeCommand(String line) async {
    final client = _client;
    if (client == null) throw StateError('未连接主机');
    return client.executeCommand(sessionId, line);
  }

  Future<void> stop() async {
    final client = _client;
    if (client == null) return;
    try {
      await client.cancel(sessionId);
    } catch (e) {
      _watchError = '停止失败：${_shortError(e)}';
      _schedulePublish();
      rethrow;
    }
  }

  Future<void> respondApproval(
    ApprovalRequest request,
    ApprovalDecision decision,
  ) async {
    final client = _client;
    if (client == null) return;
    try {
      await client.respondApproval(request, decision);
    } catch (e) {
      _watchError = '应答失败：${_shortError(e)}';
      _schedulePublish();
      rethrow;
    }
  }

  Future<void> answerQuestion(
    UserQuestionRequest request,
    List<QuestionAnswer> answers,
  ) async {
    final client = _client;
    if (client == null) return;
    try {
      await client.answerQuestion(request, answers);
    } catch (e) {
      _watchError = '回答失败：${_shortError(e)}';
      _schedulePublish();
      rethrow;
    }
  }

  Future<void> rejectQuestion(UserQuestionRequest request) async {
    final client = _client;
    if (client == null) return;
    try {
      await client.rejectQuestion(request);
    } catch (e) {
      _watchError = '拒绝失败：${_shortError(e)}';
      _schedulePublish();
      rethrow;
    }
  }

  /// 向上翻一页历史。失败只记在快照里，不弹走已有内容。
  Future<void> loadOlder() async {
    if (_loadingOlder) return;
    final client = _client;
    final newest = _transcript.newestSeq;
    final oldest = _transcript.oldestSeq;
    if (client == null || newest == null || oldest == null) return;
    _loadingOlder = true;
    try {
      final page = await client.history(
        sessionId,
        throughSeq: newest,
        beforeSeq: oldest,
        maxMessages: 100,
      );
      for (final event in page.events) {
        _transcript.apply(event);
      }
      _transcript.hasMoreHistory = page.hasMore;
      _publish();
    } catch (e) {
      _watchError = '读取历史失败：${_shortError(e)}';
      _publish();
    } finally {
      _loadingOlder = false;
    }
  }

  Future<void> selectModel({
    required String provider,
    required String model,
    String? reasoningEffort,
  }) async {
    final client = _client;
    if (client == null) throw StateError('未连接主机');
    final selected = await client.setModel(
      sessionId,
      provider: provider,
      model: model,
      reasoningEffort: reasoningEffort,
    );
    _modelOverride = selected;
    _schedulePublish();
  }

  void clearError() {
    _watchError = null;
    _schedulePublish();
  }

  String _shortError(Object e) {
    final text = e.toString();
    return text.length <= 200 ? text : '${text.substring(0, 200)}…';
  }

  static String _uuidV4() {
    final r = Random.secure();
    final bytes = List<int>.generate(16, (_) => r.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}

final chatProvider = NotifierProvider.autoDispose
    .family<ChatController, ChatSnapshot, String>(ChatController.new);
