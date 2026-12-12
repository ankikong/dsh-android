import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'hosts.dart';

/// 上次打开的会话，绑定到当时的主机。
///
/// [sessionId] 为 null 表示上一次显式停在「没选会话」的状态。
class SessionSelection {
  const SessionSelection({required this.hostId, required this.sessionId});

  final String hostId;
  final String? sessionId;
}

/// 把当前会话选择存进普通偏好，冷启动（返回桌面后重进、进程被杀）时恢复。
///
/// 只保存一条记录并绑定主机，与 dsh-Go 的 `last_session_selection` 语义一致：
/// 在 B 主机选会话会覆盖 A 主机的那条记录，不会把 A 的会话 id 拿到 B 上打开。
/// 会话 id 不是凭据，放普通偏好即可。
class SessionSelectionStore {
  const SessionSelectionStore(this._prefs);

  static const key = 'session.selection.v1';

  final SharedPreferences _prefs;

  SessionSelection? read() {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final hostId = decoded['hostId'];
      final sessionId = decoded['sessionId'];
      if (hostId is! String || hostId.isEmpty) return null;
      if (sessionId != null && (sessionId is! String || sessionId.isEmpty)) {
        return null;
      }
      return SessionSelection(hostId: hostId, sessionId: sessionId as String?);
    } catch (_) {
      // 值损坏时按「没选过」处理；下一次选择会覆盖它。
      return null;
    }
  }

  Future<void> write(SessionSelection selection) => _prefs.setString(
    key,
    jsonEncode({
      'hostId': selection.hostId,
      'sessionId': selection.sessionId,
    }),
  );
}

final sessionSelectionStoreProvider = Provider<SessionSelectionStore>(
  (ref) => SessionSelectionStore(ref.watch(sharedPreferencesProvider)),
);
