import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/chat.dart';
import '../../state/agent_presets.dart';
import '../../state/models.dart';
import '../../state/server_settings.dart';
import '../../state/sessions.dart';
import '../common/format.dart';
import '../files/files_page.dart';
import '../theme/theme.dart';
import 'approval_card.dart';
import 'agent_preset_chip.dart';
import 'chat_session_scope.dart';
import 'composer.dart';
import 'deliverables_card.dart';
import 'dock_bars.dart';
import 'chat_entries.dart';
import 'message_rows.dart';
import 'tool_group.dart';
import 'turn_footer.dart';
import 'turn_process.dart';
import 'question_card.dart';

class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  final _scroll = ScrollController();
  bool _stick = true;
  bool _userScrolling = false;
  bool _showJump = false;
  bool _loadingOlder = false;
  final _entryCache = <String, _CachedEntry>{};
  Widget? _composer;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(ChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionId != widget.sessionId) {
      _entryCache.clear();
      _composer = null;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final atBottom = _scroll.position.extentAfter < 2;
    final stick = atBottom && !_userScrolling;
    if (stick != _stick || (!stick) != _showJump) {
      setState(() {
        _stick = stick;
        _showJump = !stick;
      });
    }
  }

  void _scrollToBottom({bool animate = true}) {
    if (!_scroll.hasClients) return;
    final target = _scroll.position.maxScrollExtent;
    if (animate) {
      _scroll.animateTo(
        target,
        duration: AppMotion.standard,
        curve: AppMotion.glide,
      );
    } else {
      _scroll.jumpTo(target);
    }
  }

  void _keepAtBottom() {
    if (!_stick || _userScrolling) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  void _openSubagent(String id) {
    final sessions = ref.read(sessionsProvider).value;
    if (sessions?.byId(id) == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('子代理会话尚未出现在列表里')));
      return;
    }
    ref.read(selectedSessionProvider.notifier).select(id);
  }

  void _showTodoHistory() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TodoHistoryPage(
          entries: ref.read(chatProvider(widget.sessionId)).todoHistory,
        ),
      ),
    );
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder) return;
    setState(() => _loadingOlder = true);
    try {
      await ref.read(chatProvider(widget.sessionId).notifier).loadOlder();
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(chatProvider(widget.sessionId));
    _keepAtBottom();
    final hasLoadOlder = snapshot.hasMore;
    final approvals = snapshot.approvals.values.toList();
    final questions = snapshot.questions.values.toList();
    final entries = buildChatEntries(
      snapshot.items,
      snapshot.turns,
      presented: snapshot.presentedByTurn,
    );
    final entryKeys = {for (final entry in entries) entry.key};
    _entryCache.removeWhere((key, _) => !entryKeys.contains(key));
    final waitingForModel = snapshot.waitingForFirstToken;
    final sessionMeta = ref.watch(
      sessionsProvider.select((state) {
        final session = state.value?.byId(widget.sessionId);
        return (
          cwd: session?.cwd,
          blank: session?.blank,
          preset: session?.projections.agentPreset,
        );
      }),
    );
    final cwd = sessionMeta.cwd;
    final presets = ref.watch(agentPresetProvider).value;
    final composer = _composer ??= _ComposerHost(sessionId: widget.sessionId);
    final agentPreset = effectiveAgentPresetId(
      sessionPreset: sessionMeta.preset ?? snapshot.agentPreset,
      presets: presets,
    );
    final agentPresetLocked = sessionMeta.blank == false;
    final itemCount =
        (hasLoadOlder ? 1 : 0) +
        entries.length +
        snapshot.pending.length +
        approvals.length +
        questions.length +
        (waitingForModel ? 1 : 0);

    return Column(
      children: [
        ?_offlineBanner(snapshot),
        Expanded(
          child: Stack(
            children: [
              if (snapshot.loading &&
                  snapshot.items.isEmpty &&
                  snapshot.pending.isEmpty)
                const Center(child: CircularProgressIndicator())
              else if (itemCount == 0)
                _ChatEmpty(
                  sessionId: widget.sessionId,
                  agentPreset: agentPreset,
                  agentPresetLocked: agentPresetLocked,
                )
              else
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (notification is ScrollStartNotification &&
                            notification.dragDetails != null) {
                          _userScrolling = true;
                        } else if (notification is ScrollEndNotification) {
                          _userScrolling = false;
                          _onScroll();
                        }
                        return false;
                      },
                      child: ChatSessionScope(
                        sessionId: widget.sessionId,
                        baseDir: cwd,
                        child: ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                          itemCount: itemCount,
                          itemBuilder: (context, index) {
                            var i = index;
                            if (hasLoadOlder) {
                              if (i == 0) {
                                return Center(
                                  child: TextButton(
                                    onPressed: _loadingOlder
                                        ? null
                                        : _loadOlder,
                                    child: _loadingOlder
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Text('加载更早的消息'),
                                  ),
                                );
                              }
                              i--;
                            }
                            if (i < entries.length) {
                              return _entryWidget(entries[i], cwd);
                            }
                            i -= entries.length;
                            if (i < snapshot.pending.length) {
                              final prompt = snapshot.pending[i];
                              return PendingPromptRow(
                                key: ValueKey('pending-${prompt.requestId}'),
                                prompt: prompt,
                              );
                            }
                            i -= snapshot.pending.length;
                            if (i < approvals.length) {
                              final request = approvals[i];
                              return ApprovalCard(
                                key: ValueKey('approval-${request.eventId}'),
                                sessionId: widget.sessionId,
                                request: request,
                              );
                            }
                            i -= approvals.length;
                            if (i < questions.length) {
                              final request = questions[i];
                              return QuestionCard(
                                key: ValueKey('question-${request.eventId}'),
                                sessionId: widget.sessionId,
                                request: request,
                              );
                            }
                            return const WaitingForModelRow();
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              if (_showJump)
                Positioned(
                  right: 16,
                  bottom: 12,
                  child: GlassSurface(
                    tier: GlassTier.chrome,
                    circle: true,
                    onTap: () => _scrollToBottom(),
                    child: const SizedBox(
                      width: 40,
                      height: 40,
                      child: Icon(AppIcons.scrollToBottom, size: 20),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (snapshot.todos?.isNotEmpty ?? false)
          TodoDockBar(todos: snapshot.todos!, onHistory: _showTodoHistory),
        if (snapshot.goal != null)
          GoalDockBar(goal: snapshot.goal!, sessionId: widget.sessionId),
        if (snapshot.error != null)
          _ErrorBar(
            message: '${snapshot.error}',
            onClose: () =>
                ref.read(chatProvider(widget.sessionId).notifier).clearError(),
          ),
        composer,
      ],
    );
  }

  void _openPresented(PresentedFile file, String? cwd) {
    final path = resolveSessionPath(file.path, cwd: cwd);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FilePreviewPage(
          sessionId: widget.sessionId,
          path: path,
          name: basenameOf(path),
        ),
      ),
    );
  }

  Widget _entryWidget(ChatEntry entry, String? cwd) {
    final cached = _entryCache[entry.key];
    if (cached != null &&
        cached.cwd == cwd &&
        _sameEntry(cached.entry, entry)) {
      return cached.widget;
    }
    final widget = _buildEntryWidget(entry, cwd);
    _entryCache[entry.key] = _CachedEntry(entry, widget, cwd);
    return widget;
  }

  static bool _sameEntry(ChatEntry a, ChatEntry b) {
    if (identical(a, b)) return true;
    if (a.key != b.key) return false;
    return switch (a) {
      ChatItemEntry(:final item) =>
        b is ChatItemEntry && identical(item, b.item),
      ToolGroupEntry(:final tools) =>
        b is ToolGroupEntry && _sameTools(tools, b.tools),
      TurnProcessEntry(:final process) =>
        b is TurnProcessEntry &&
            process.length == b.process.length &&
            _sameEntries(process, b.process),
      TurnDeliverablesEntry(:final files) =>
        b is TurnDeliverablesEntry &&
            files.length == b.files.length &&
            _sameFiles(files, b.files),
      TurnFooterEntry(:final trace, :final answerText) =>
        b is TurnFooterEntry &&
            identical(trace, b.trace) &&
            answerText == b.answerText,
    };
  }

  static bool _sameTools(List<ToolChatItem> a, List<ToolChatItem> b) {
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  static bool _sameEntries(List<ChatEntry> a, List<ChatEntry> b) {
    for (var i = 0; i < a.length; i++) {
      if (!_sameEntry(a[i], b[i])) return false;
    }
    return true;
  }

  static bool _sameFiles(List<PresentedFile> a, List<PresentedFile> b) {
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  Widget _buildEntryWidget(ChatEntry entry, String? cwd) => switch (entry) {
    ChatItemEntry(:final item) => switch (item) {
      UserChatItem() => UserMessageRow(key: ValueKey(item.key), item: item),
      AssistantChatItem() => AssistantMessageRow(
        key: ValueKey(item.key),
        item: item,
      ),
      ToolChatItem() => ToolMessageRow(
        key: ValueKey(item.key),
        item: item,
        sessionId: widget.sessionId,
        onOpenSubagent: _openSubagent,
      ),
      NoticeChatItem() => NoticeMessageRow(key: ValueKey(item.key), item: item),
    },
    ToolGroupEntry(:final tools) => ToolGroupMessageRow(
      key: ValueKey(entry.key),
      tools: tools,
      sessionId: widget.sessionId,
      onOpenSubagent: _openSubagent,
    ),
    TurnProcessEntry() => TurnProcessMessageRow(
      key: ValueKey(entry.key),
      entry: entry,
      builder: (child) => _entryWidget(child, cwd),
    ),
    TurnDeliverablesEntry(:final files) => DeliverablesCard(
      key: ValueKey(entry.key),
      files: files,
      onOpen: (file) => _openPresented(file, cwd),
    ),
    TurnFooterEntry() => TurnFooterMessageRow(
      key: ValueKey(entry.key),
      entry: entry,
    ),
  };

  Widget? _offlineBanner(ChatSnapshot snapshot) {
    final state = snapshot.connectionState;
    if (state == DshConnectionState.reconnecting ||
        state == DshConnectionState.connecting) {
      return const _ConnectionBanner(text: '正在重新连接主机…');
    }
    if (state == DshConnectionState.unauthorized) {
      return const _ConnectionBanner(text: '登录已失效，请到主机页重新配对。', danger: true);
    }
    return null;
  }
}

class _ConnectionBanner extends StatelessWidget {
  const _ConnectionBanner({required this.text, this.danger = false});

  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: danger ? colors.dangerContainer : colors.warningContainer,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: textTheme.labelSmall?.copyWith(
          color: danger ? colors.onDangerContainer : colors.onWarningContainer,
        ),
      ),
    );
  }
}

class _ErrorBar extends StatelessWidget {
  const _ErrorBar({required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: colors.dangerContainer,
        borderRadius: BorderRadius.circular(AppShape.md),
      ),
      child: Row(
        children: [
          Icon(AppIcons.error, size: 15, color: colors.onDangerContainer),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              message,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: colors.onDangerContainer,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onClose,
            icon: Icon(
              AppIcons.close,
              size: 16,
              color: colors.onDangerContainer,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatEmpty extends StatelessWidget {
  const _ChatEmpty({
    required this.sessionId,
    required this.agentPreset,
    required this.agentPresetLocked,
  });

  final String sessionId;
  final String? agentPreset;
  final bool agentPresetLocked;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        // 键盘弹出或横屏时可用高度会小于空态内容；允许滚动，避免 Column
        // 被压缩成 overflow（模式行加入后更容易触发）。
        final minHeight = constraints.maxHeight - 60;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(30),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: minHeight > 0 ? minHeight : 0,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      AppIcons.chat,
                      size: 26,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('开始新的对话', style: text.titleMedium),
                  const SizedBox(height: 6),
                  Text(
                    '消息、工具调用和文件都在你的主机上处理。',
                    style: text.bodySmall?.copyWith(color: colors.textTertiary),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AgentPresetChip(
                        sessionId: sessionId,
                        presetId: agentPreset,
                        locked: agentPresetLocked,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        agentPresetLocked ? '模式已固定' : '开始前可切换',
                        style: text.labelSmall?.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CachedEntry {
  const _CachedEntry(this.entry, this.widget, this.cwd);

  final ChatEntry entry;
  final Widget widget;
  final String? cwd;
}

/// 固定 chrome：只订阅输入条需要的字段，父级因流式 token 重建时不会跟着重建。
class _ComposerHost extends ConsumerWidget {
  const _ComposerHost({required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(
      chatProvider(sessionId).select(
        (s) => (
          running: s.running,
          inbox: s.inbox.length,
          modelProvider: s.model?.provider,
          modelName: s.model?.model,
          modelEffort: s.model?.reasoningEffort,
          usage: s.usage,
          permissionPreset: s.permissionPreset,
          agentPreset: s.agentPreset,
        ),
      ),
    );
    final sessionMeta = ref.watch(
      sessionsProvider.select((state) {
        final session = state.value?.byId(sessionId);
        return (
          blank: session?.blank,
          preset: session?.projections.agentPreset,
          projections: session?.projections,
        );
      }),
    );
    final presets = ref.watch(agentPresetProvider).value;
    final liveModel = state.modelProvider == null || state.modelName == null
        ? null
        : ModelSelection(
            provider: state.modelProvider!,
            model: state.modelName!,
            reasoningEffort: state.modelEffort,
          );
    final model = effectiveModelSelection(
      live: liveModel,
      projections: sessionMeta.projections,
      hostDefault: ref.watch(modelCatalogProvider).value?.defaultSelection,
    );
    final agentPreset = effectiveAgentPresetId(
      sessionPreset: sessionMeta.preset ?? state.agentPreset,
      presets: presets,
    );
    final defaultMode = ref.watch(serverBusyEnterProvider);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Composer(
          sessionId: sessionId,
          running: state.running,
          inboxCount: state.inbox,
          model: model,
          usage: state.usage,
          permissionPreset: state.permissionPreset,
          agentPreset: agentPreset,
          agentPresetLocked: sessionMeta.blank == false,
          defaultMode: defaultMode,
        ),
      ),
    );
  }
}
