import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/notifications.dart';
import '../../state/sessions.dart';

/// 处理系统通知点击：把通知里的会话 id 设为当前会话，并回到聊天根路由。
///
/// 冷启动时由原生侧把启动 Intent 里的会话 id 暂存，首帧后通过
/// `takePendingOpenSession` 取回；应用已运行时原生侧直接调 `openSession`。
class NotificationTapHandler extends ConsumerStatefulWidget {
  const NotificationTapHandler({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<NotificationTapHandler> createState() =>
      _NotificationTapHandlerState();
}

class _NotificationTapHandlerState extends ConsumerState<NotificationTapHandler>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    notificationsChannel.setMethodCallHandler(_onMethodCall);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_consumePending());
    });
  }

  @override
  void dispose() {
    notificationsChannel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 原生侧没来得及把点击事件直接送进 Dart 时（例如引擎刚重建），
    // 它在 resumed 时还留着 pending，这里补收一次。
    if (state == AppLifecycleState.resumed) {
      unawaited(_consumePending());
    }
  }

  Future<dynamic> _onMethodCall(MethodCall call) async {
    if (call.method == 'openSession' && call.arguments is String) {
      _openSession(call.arguments as String);
    }
    return null;
  }

  Future<void> _consumePending() async {
    try {
      final sessionId = await notificationsChannel.invokeMethod<String>(
        'takePendingOpenSession',
      );
      if (sessionId != null && sessionId.isNotEmpty && mounted) {
        _openSession(sessionId);
      }
    } on MissingPluginException {
      // 测试或非 Android 平台没有这个通道。
    } on PlatformException {
      // 通知跳转是增强路径，失败不影响启动。
    }
  }

  void _openSession(String sessionId) {
    final id = sessionId.trim();
    if (id.isEmpty || !mounted) return;
    ref.read(selectedSessionProvider.notifier).select(id);
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
