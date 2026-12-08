import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'hosts.dart';

/// 按「主机 + 会话」保存输入框草稿。凭据无关，放普通偏好即可。
class DraftStore {
  const DraftStore(this._prefs);

  final SharedPreferences _prefs;

  String _key(String hostId, String sessionId) => 'draft.v1.$hostId.$sessionId';

  String? read(String hostId, String sessionId) {
    final value = _prefs.getString(_key(hostId, sessionId));
    return value == null || value.isEmpty ? null : value;
  }

  Future<void> write(String hostId, String sessionId, String text) async {
    final key = _key(hostId, sessionId);
    if (text.trim().isEmpty) {
      await _prefs.remove(key);
    } else {
      await _prefs.setString(key, text);
    }
  }

  Future<void> clear(String hostId, String sessionId) =>
      _prefs.remove(_key(hostId, sessionId));
}

final draftStoreProvider = Provider<DraftStore>(
  (ref) => DraftStore(ref.watch(sharedPreferencesProvider)),
);
