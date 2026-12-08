import 'dart:convert';

import 'package:dsh_client/dsh_client.dart' show DshCookie;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'web_host.dart';

/// 凭据存储接口：生产实现走 Android Keystore，测试用内存实现。
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureSecretStore implements SecretStore {
  const SecureSecretStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// 主机列表 + 当前主机（普通偏好）与 token / cookie（secure storage）。
class HostStore {
  HostStore(this._prefs, {SecretStore? secrets})
    : _secrets = secrets ?? const SecureSecretStore();

  static const _hostsKey = 'hosts.v1';
  static const _activeKey = 'hosts.active.v1';

  final SharedPreferences _prefs;
  final SecretStore _secrets;

  HostsState load() {
    final hosts = <WebHost>[];
    final raw = _prefs.getString(_hostsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            final host = WebHost.fromJson(item);
            if (host != null) hosts.add(host);
          }
        }
      } catch (_) {
        // 损坏的列表按空处理；不覆盖原值，下一次写入才替换。
      }
    }
    var activeId = _prefs.getString(_activeKey);
    if (activeId != null && !hosts.any((h) => h.id == activeId)) {
      activeId = null;
    }
    activeId ??= hosts.isEmpty ? null : hosts.first.id;
    return HostsState(hosts: List.unmodifiable(hosts), activeId: activeId);
  }

  Future<void> saveHosts(HostsState state) async {
    await _prefs.setString(
      _hostsKey,
      jsonEncode([for (final h in state.hosts) h.toJson()]),
    );
    final active = state.activeId;
    if (active == null) {
      await _prefs.remove(_activeKey);
    } else {
      await _prefs.setString(_activeKey, active);
    }
  }

  Future<String?> readToken(String hostId) async {
    try {
      return await _secrets.read(WebSecrets.tokenKey(hostId));
    } catch (_) {
      return null;
    }
  }

  Future<void> writeToken(String hostId, String token) =>
      _secrets.write(WebSecrets.tokenKey(hostId), token);

  Future<DshCookie?> readCookie(
    String hostId, {
    required String authority,
  }) async {
    try {
      final raw = await _secrets.read(WebSecrets.cookieKey(hostId));
      if (raw == null || raw.isEmpty) return null;
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return null;
      final cookie = DshCookie.fromJson(map);
      if (cookie.name.isEmpty ||
          cookie.value.isEmpty ||
          cookie.authority != authority) {
        await _secrets.delete(WebSecrets.cookieKey(hostId));
        return null;
      }
      if (cookie.isExpiredAt(DateTime.now())) {
        await _secrets.delete(WebSecrets.cookieKey(hostId));
        return null;
      }
      return cookie;
    } catch (_) {
      return null;
    }
  }

  Future<void> writeCookie(String hostId, DshCookie cookie) =>
      _secrets.write(WebSecrets.cookieKey(hostId), jsonEncode(cookie.toJson()));

  Future<void> deleteCookie(String hostId) =>
      _secrets.delete(WebSecrets.cookieKey(hostId));

  Future<Map<String, String>> readHeaders(String hostId) async {
    try {
      final raw = await _secrets.read(WebSecrets.headersKey(hostId));
      if (raw == null || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return {
        for (final entry in decoded.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> writeHeaders(String hostId, Map<String, String> headers) async {
    if (headers.isEmpty) {
      await _secrets.delete(WebSecrets.headersKey(hostId));
    } else {
      await _secrets.write(WebSecrets.headersKey(hostId), jsonEncode(headers));
    }
  }

  Future<void> deleteSecrets(String hostId) async {
    await _secrets.delete(WebSecrets.tokenKey(hostId));
    await _secrets.delete(WebSecrets.cookieKey(hostId));
    await _secrets.delete(WebSecrets.headersKey(hostId));
  }
}

class HostsState {
  const HostsState({required this.hosts, required this.activeId});

  final List<WebHost> hosts;
  final String? activeId;

  WebHost? get active {
    final id = activeId;
    if (id == null) return null;
    for (final host in hosts) {
      if (host.id == id) return host;
    }
    return null;
  }

  WebHost? byId(String id) {
    for (final host in hosts) {
      if (host.id == id) return host;
    }
    return null;
  }

  HostsState copyWith({
    List<WebHost>? hosts,
    String? activeId,
    bool clearActive = false,
  }) => HostsState(
    hosts: hosts ?? this.hosts,
    activeId: clearActive ? null : (activeId ?? this.activeId),
  );
}
