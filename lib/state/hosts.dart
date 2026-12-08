import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../client/host_store.dart';
import '../client/web_host.dart';

/// SharedPreferences 实例，由 main() 载入后覆盖。
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError(),
);

/// 为了测试可替换：真实实现是 HostStore，需要 SharedPreferences。
final hostStoreProvider = Provider<HostStore>(
  (ref) => HostStore(ref.watch(sharedPreferencesProvider)),
);

class HostsController extends Notifier<HostsState> {
  HostStore get _store => ref.read(hostStoreProvider);

  @override
  HostsState build() => _store.load();

  WebHost? get active => state.active;

  /// 保存新主机并选中；[token] 为空表示只占位（用户稍后再贴）。
  Future<WebHost> add({
    required String name,
    required Uri baseUri,
    String? token,
    Map<String, String> headers = const {},
  }) async {
    final host = WebHost(
      id: WebHost.newId(),
      name: name.trim().isEmpty ? baseUri.host : name.trim(),
      url: baseUri.toString(),
      lastUsedAt: DateTime.now(),
    );
    if (token != null && token.isNotEmpty) {
      await _store.writeToken(host.id, token);
    }
    if (headers.isNotEmpty) {
      await _store.writeHeaders(host.id, headers);
    }
    final next = state.copyWith(
      hosts: [...state.hosts, host],
      activeId: host.id,
    );
    state = next;
    await _store.saveHosts(next);
    return host;
  }

  /// 改地址后凭据不再匹配：清掉 cookie 与 token，要求重新配对。
  Future<void> update(
    WebHost host, {
    String? token,
    Map<String, String>? headers,
    bool addressChanged = false,
  }) async {
    if (addressChanged) {
      await _store.deleteSecrets(host.id);
    }
    if (token != null && token.isNotEmpty) {
      await _store.writeToken(host.id, token);
    }
    if (headers != null) {
      await _store.writeHeaders(host.id, headers);
    }
    final hosts = [
      for (final h in state.hosts)
        if (h.id == host.id) host else h,
    ];
    final next = state.copyWith(hosts: hosts);
    state = next;
    await _store.saveHosts(next);
  }

  Future<void> remove(String id) async {
    await _store.deleteSecrets(id);
    final hosts = [
      for (final h in state.hosts)
        if (h.id != id) h,
    ];
    var activeId = state.activeId;
    if (activeId == id) {
      activeId = hosts.isEmpty ? null : _mostRecentHost(hosts).id;
    }
    final next = HostsState(hosts: hosts, activeId: activeId);
    state = next;
    await _store.saveHosts(next);
  }

  Future<void> select(String id) async {
    final host = state.byId(id);
    if (host == null) return;
    final used = host.copyWith(lastUsedAt: DateTime.now());
    final hosts = [
      for (final h in state.hosts)
        if (h.id == id) used else h,
    ];
    final next = state.copyWith(hosts: hosts, activeId: id);
    state = next;
    await _store.saveHosts(next);
  }

  Future<void> touch(String id) async {
    final host = state.byId(id);
    if (host == null) {
      return;
    }
    final hosts = [
      for (final h in state.hosts)
        if (h.id == id) host.copyWith(lastUsedAt: DateTime.now()) else h,
    ];
    final next = state.copyWith(hosts: hosts);
    state = next;
    await _store.saveHosts(next);
  }
}

/// 最近使用的在前；当前主机永远第一。
List<WebHost> orderedHosts(HostsState state) {
  final hosts = [...state.hosts];
  hosts.sort((a, b) {
    if (a.id == state.activeId) return -1;
    if (b.id == state.activeId) return 1;
    final at = a.lastUsedAt;
    final bt = b.lastUsedAt;
    if (at == null && bt == null) return 0;
    if (at == null) return 1;
    if (bt == null) return -1;
    return bt.compareTo(at);
  });
  return hosts;
}

WebHost _mostRecentHost(List<WebHost> hosts) {
  final sorted = [...hosts]
    ..sort((a, b) {
      final at = a.lastUsedAt;
      final bt = b.lastUsedAt;
      if (at == null && bt == null) return 0;
      if (at == null) return 1;
      if (bt == null) return -1;
      return bt.compareTo(at);
    });
  return sorted.first;
}

final hostsProvider = NotifierProvider<HostsController, HostsState>(
  HostsController.new,
);

final activeHostProvider = Provider<WebHost?>(
  (ref) => ref.watch(hostsProvider).active,
);
