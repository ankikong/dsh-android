import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/connection.dart';
import '../../state/notifications.dart';
import '../../state/sessions.dart';

/// 后台提醒：监听 Host 的全局 `$events`，覆盖所有会话的确认、提问、失败和结束。
///
/// 结束提醒是轻量语义（“任务已结束”）：这里没有打开会话的转录，拿不到
/// `turn/end` 的完成原因和用时。要精确语义需要为运行中的会话另开 watch。
class NotificationWatcher extends ConsumerStatefulWidget {
  const NotificationWatcher({super.key});

  @override
  ConsumerState<NotificationWatcher> createState() =>
      _NotificationWatcherState();
}

class _NotificationWatcherState extends ConsumerState<NotificationWatcher>
    with WidgetsBindingObserver {
  StreamSubscription<HostEvent>? _events;
  bool _resumed = true;

  final _seenApprovals = <String>{};
  final _seenQuestions = <String>{};
  final _running = <String, bool>{};
  final _lastErrorNotifiedAt = <String, DateTime>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resumed =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

    // 用会话目录建立 running 基线：首次看到某会话时只记录状态，不把
    // “打开 App 时就已经在跑”的历史状态当成一次新的结束。
    ref.listenManual<AsyncValue<SessionsState>>(sessionsProvider, (_, next) {
      final state = next.value;
      if (state == null) return;
      for (final session in state.all) {
        _running.putIfAbsent(session.sessionId, () => session.running);
      }
    }, fireImmediately: true);

    ref.listenManual<Stream<HostEvent>>(hostEventsProvider, (_, next) {
      unawaited(_events?.cancel());
      _events = next.listen(_onHostEvent);
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    unawaited(_events?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
  }

  void _onHostEvent(HostEvent event) {
    switch (event) {
      case ApprovalRequestedEvent(:final request):
        if (!_seenApprovals.add(request.eventId)) return;
        if (_resumed) return;
        _notify(
          NotificationKind.approval,
          request.sessionId,
          '需要确认：${request.toolName}',
        );
      case UserQuestionRequestedEvent(:final request):
        if (!_seenQuestions.add(request.eventId)) return;
        if (_resumed) return;
        _notify(
          NotificationKind.question,
          request.sessionId,
          request.questions.isEmpty
              ? '需要你的回答'
              : '需要回答：${request.questions.first.question}',
        );
      case SessionErrorEvent(:final sessionId, :final message):
        if (_resumed) return;
        _lastErrorNotifiedAt[sessionId] = DateTime.now();
        _notify(
          NotificationKind.error,
          sessionId,
          message.trim().isEmpty ? '任务失败' : message,
        );
      case SessionStatusEvent(:final sessionId, :final running):
        final wasRunning = _running[sessionId];
        _running[sessionId] = running;
        if (running || wasRunning != true || _resumed) return;
        // 同一次失败已经发过提醒时，不再补一条“任务已结束”。
        final lastError = _lastErrorNotifiedAt[sessionId];
        if (lastError != null &&
            DateTime.now().difference(lastError) < const Duration(seconds: 5)) {
          return;
        }
        // 子代理的结束会由父会话的结束再报一次，单独提醒只会制造噪音。
        if (_summary(sessionId)?.isSubagent == true) return;
        _notify(NotificationKind.turnEnd, sessionId, '任务已结束');
      default:
        return;
    }
  }

  SessionSummary? _summary(String sessionId) =>
      ref.read(sessionsProvider).value?.byId(sessionId);

  void _notify(NotificationKind kind, String sessionId, String body) {
    final summary = _summary(sessionId);
    final rawTitle = summary?.title?.trim();
    final title = rawTitle == null || rawTitle.isEmpty ? 'DSH 远程' : rawTitle;
    final displayTitle = summary?.isSubagent == true ? '子代理 · $title' : title;
    unawaited(
      ref
          .read(notificationsProvider.notifier)
          .notify(
            kind: kind,
            title: displayTitle,
            body: body,
            sessionId: sessionId,
          ),
    );
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
