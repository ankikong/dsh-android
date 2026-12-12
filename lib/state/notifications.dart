import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dsh_client/dsh_client.dart' show TurnTrace;
import 'package:shared_preferences/shared_preferences.dart';

import 'hosts.dart';

const _channel = MethodChannel('dsh/notifications');

/// 会触发系统通知的事件类型；设置页按类型分别开关。
enum NotificationKind { approval, question, error, turnEnd }

class NotificationSettings {
  const NotificationSettings({
    this.enabled = false,
    this.keepAlive = false,
    this.approvals = true,
    this.questions = true,
    this.errors = true,
    this.turnEnd = true,
  });

  /// 总开关：关闭后不再发送任何提醒，也会停止保活服务。
  final bool enabled;

  /// 状态栏常驻通知，保持远程连接。
  final bool keepAlive;

  /// 以下三个是提醒内容分类，默认全开：老配置升级后行为保持不变。
  final bool approvals;
  final bool questions;
  final bool errors;
  final bool turnEnd;

  bool allows(NotificationKind kind) => switch (kind) {
    NotificationKind.approval => approvals,
    NotificationKind.question => questions,
    NotificationKind.error => errors,
    NotificationKind.turnEnd => turnEnd,
  };

  bool get hasAnyKind => approvals || questions || errors || turnEnd;

  NotificationSettings copyWith({
    bool? enabled,
    bool? keepAlive,
    bool? approvals,
    bool? questions,
    bool? errors,
    bool? turnEnd,
  }) => NotificationSettings(
    enabled: enabled ?? this.enabled,
    keepAlive: keepAlive ?? this.keepAlive,
    approvals: approvals ?? this.approvals,
    questions: questions ?? this.questions,
    errors: errors ?? this.errors,
    turnEnd: turnEnd ?? this.turnEnd,
  );
}

/// 跟踪会话中已经结束的轮次，判断是否出现了新的「正常完成」轮。
///
/// 首次快照只建立基线，不把历史完成轮当成新结束；一次快照里连续结束多轮时
/// 取完成序号最大的那轮，避免漏掉或重复通知。
class TurnCompletionTracker {
  int? _lastEndSeq;
  bool _initialized = false;

  TurnTrace? update(List<TurnTrace> turns) {
    TurnTrace? newest;
    var maxEndSeq = _lastEndSeq;
    for (final turn in turns) {
      final endSeq = turn.endSeq;
      if (endSeq == null) continue;
      if (_lastEndSeq != null && endSeq <= _lastEndSeq!) continue;
      if (maxEndSeq == null || endSeq > maxEndSeq) maxEndSeq = endSeq;
      if (turn.endReason?.isCompleted != true) continue;
      if (newest == null || endSeq > newest.endSeq!) newest = turn;
    }
    if (!_initialized) {
      _initialized = true;
      _lastEndSeq = maxEndSeq;
      return null;
    }
    if (maxEndSeq == _lastEndSeq) return null;
    _lastEndSeq = maxEndSeq;
    return newest;
  }

  void reset() {
    _initialized = false;
    _lastEndSeq = null;
  }
}

class NotificationController extends Notifier<NotificationSettings> {
  static const _enabledKey = 'notifications.enabled';
  static const _keepAliveKey = 'notifications.keepAlive';
  static const _approvalsKey = 'notifications.approvals';
  static const _questionsKey = 'notifications.questions';
  static const _errorsKey = 'notifications.errors';
  static const _turnEndKey = 'notifications.turnEnd';

  @override
  NotificationSettings build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final settings = NotificationSettings(
      enabled: prefs.getBool(_enabledKey) ?? false,
      keepAlive: prefs.getBool(_keepAliveKey) ?? false,
      approvals: prefs.getBool(_approvalsKey) ?? true,
      questions: prefs.getBool(_questionsKey) ?? true,
      errors: prefs.getBool(_errorsKey) ?? true,
      turnEnd: prefs.getBool(_turnEndKey) ?? true,
    );
    Future.microtask(_syncService);
    return settings;
  }

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  Future<void> _syncService() async {
    if (state.enabled && state.keepAlive) {
      await _invoke('startKeepAlive');
    } else {
      await _invoke('stopKeepAlive');
    }
  }

  Future<bool> setEnabled(bool enabled) async {
    if (enabled) {
      final granted = await _requestPermission();
      if (!granted) return false;
    }
    state = state.copyWith(
      enabled: enabled,
      keepAlive: enabled && state.keepAlive,
    );
    await _prefs.setBool(_enabledKey, state.enabled);
    await _prefs.setBool(_keepAliveKey, state.keepAlive);
    await _syncService();
    return true;
  }

  Future<void> setKeepAlive(bool keepAlive) async {
    if (keepAlive) {
      if (!state.enabled) {
        final granted = await setEnabled(true);
        if (!granted) return;
      }
      await _invoke('startKeepAlive');
    } else {
      await _invoke('stopKeepAlive');
    }
    state = state.copyWith(keepAlive: keepAlive);
    await _prefs.setBool(_keepAliveKey, keepAlive);
  }

  Future<void> setApprovals(bool value) async {
    state = state.copyWith(approvals: value);
    await _prefs.setBool(_approvalsKey, value);
  }

  Future<void> setQuestions(bool value) async {
    state = state.copyWith(questions: value);
    await _prefs.setBool(_questionsKey, value);
  }

  Future<void> setErrors(bool value) async {
    state = state.copyWith(errors: value);
    await _prefs.setBool(_errorsKey, value);
  }

  Future<void> setTurnEnd(bool value) async {
    state = state.copyWith(turnEnd: value);
    await _prefs.setBool(_turnEndKey, value);
  }

  /// 发送一条分类提醒；分类开关和总开关都在这里统一判断。
  Future<void> notify({
    required NotificationKind kind,
    required String title,
    required String body,
  }) async {
    if (!state.enabled || !state.allows(kind)) return;
    await _post(title: title, body: body);
  }

  /// 设置页的「发送测试提醒」；不经过分类判断，但仍要求总开关打开。
  Future<bool> sendTestNotification() async {
    if (!state.enabled) return false;
    await _post(title: 'DSH 远程', body: '测试提醒：铃声和震动已按当前设置生效。');
    return true;
  }

  Future<void> _post({required String title, required String body}) async {
    try {
      await _channel.invokeMethod<void>('notify', {
        'id': DateTime.now().millisecondsSinceEpoch.remainder(100000),
        'title': title,
        'body': body,
      });
    } on MissingPluginException catch (_) {
      // Tests / unsupported platform.
    } catch (_) {
      // A notification failure must never break the chat.
    }
  }

  /// 系统是否允许本应用发通知；查不到时按允许处理，避免误报提示条。
  Future<bool> checkPermission() async {
    try {
      return await _channel.invokeMethod<bool>('areNotificationsEnabled') ??
          true;
    } on MissingPluginException catch (_) {
      return true;
    } catch (_) {
      return true;
    }
  }

  /// 打开系统的本应用通知设置（选铃声/重要性）；页面自己负责失败提示。
  Future<bool> openSystemSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openNotificationSettings') ??
          false;
    } on MissingPluginException catch (_) {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _requestPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } on MissingPluginException catch (_) {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _invoke(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } catch (_) {
      // Notification service unavailable: keep the setting, no crash.
    }
  }
}

final notificationsProvider =
    NotifierProvider<NotificationController, NotificationSettings>(
      NotificationController.new,
    );
