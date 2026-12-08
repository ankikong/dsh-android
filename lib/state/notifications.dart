import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'hosts.dart';

const _channel = MethodChannel('dsh/notifications');

class NotificationSettings {
  const NotificationSettings({this.enabled = false, this.keepAlive = false});

  final bool enabled;
  final bool keepAlive;

  NotificationSettings copyWith({bool? enabled, bool? keepAlive}) =>
      NotificationSettings(
        enabled: enabled ?? this.enabled,
        keepAlive: keepAlive ?? this.keepAlive,
      );
}

class NotificationController extends Notifier<NotificationSettings> {
  static const _enabledKey = 'notifications.enabled';
  static const _keepAliveKey = 'notifications.keepAlive';

  @override
  NotificationSettings build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final settings = NotificationSettings(
      enabled: prefs.getBool(_enabledKey) ?? false,
      keepAlive: prefs.getBool(_keepAliveKey) ?? false,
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

  Future<void> notify({required String title, required String body}) async {
    if (!state.enabled) return;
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
