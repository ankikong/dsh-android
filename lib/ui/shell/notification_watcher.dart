import 'package:flutter/material.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/chat.dart';
import '../../state/notifications.dart';
import '../common/format.dart';

/// Watches the open conversation while the app is in the background and emits
/// system notifications for new approvals, questions, failures and finished turns.
class NotificationWatcher extends ConsumerStatefulWidget {
  const NotificationWatcher({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<NotificationWatcher> createState() =>
      _NotificationWatcherState();
}

class _NotificationWatcherState extends ConsumerState<NotificationWatcher>
    with WidgetsBindingObserver {
  late final ProviderSubscription<ChatSnapshot> _sub;
  bool _resumed = true;
  final _seenApprovals = <String>{};
  final _seenQuestions = <String>{};
  int _lastErrorSeq = -1;
  final _turnEnds = TurnCompletionTracker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resumed =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _sub = ref.listenManual<ChatSnapshot>(
      chatProvider(widget.sessionId),
      _onSnapshot,
      fireImmediately: true,
    );
  }

  @override
  void didUpdateWidget(NotificationWatcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionId != widget.sessionId) {
      _sub.close();
      _seenApprovals.clear();
      _seenQuestions.clear();
      _lastErrorSeq = -1;
      _turnEnds.reset();
      _sub = ref.listenManual<ChatSnapshot>(
        chatProvider(widget.sessionId),
        _onSnapshot,
        fireImmediately: true,
      );
    }
  }

  @override
  void dispose() {
    _sub.close();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
  }

  void _onSnapshot(ChatSnapshot? previous, ChatSnapshot next) {
    final notifier = ref.read(notificationsProvider.notifier);
    final title = next.title?.trim().isNotEmpty == true
        ? next.title!
        : 'DSH 远程';
    final completed = _turnEnds.update(next.turns);
    if (!_resumed && completed != null) {
      final duration = completed.duration;
      notifier.notify(
        kind: NotificationKind.turnEnd,
        title: title,
        body: duration == null
            ? '任务已完成'
            : '任务已完成 · 用时 ${formatDuration(duration)}',
      );
    }
    if (_resumed) {
      _seenApprovals
        ..clear()
        ..addAll(next.approvals.keys);
      _seenQuestions
        ..clear()
        ..addAll(next.questions.keys);
      for (final item in next.items) {
        if (item is NoticeChatItem && item.kind == 'error') {
          _lastErrorSeq = item.seq;
        }
      }
      return;
    }
    for (final request in next.approvals.values) {
      if (_seenApprovals.add(request.eventId)) {
        notifier.notify(
          kind: NotificationKind.approval,
          title: title,
          body: '需要确认：${request.toolName}',
        );
      }
    }
    for (final request in next.questions.values) {
      if (_seenQuestions.add(request.eventId)) {
        final question = request.questions.isEmpty
            ? '需要你的回答'
            : request.questions.first.question;
        notifier.notify(
          kind: NotificationKind.question,
          title: title,
          body: '需要回答：$question',
        );
      }
    }
    for (final item in next.items.whereType<NoticeChatItem>()) {
      final seq = item.seq;
      if (item.kind == 'error' && seq > _lastErrorSeq) {
        _lastErrorSeq = seq;
        notifier.notify(
          kind: NotificationKind.error,
          title: title,
          body: item.text,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
