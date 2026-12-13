import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../client/connection.dart';
import '../client/web_host.dart';
import 'hosts.dart';

/// 当前连接的远程 Host。UI 只从这里拿 [DshClient]。
class RemoteConnection {
  const RemoteConnection({
    required this.host,
    required this.client,
    required this.muxState,
  });

  final WebHost host;
  final DshClient client;
  final DshConnectionState muxState;

  bool get connected => muxState == DshConnectionState.connected;
  bool get reconnecting => muxState == DshConnectionState.reconnecting;

  RemoteConnection copyWith({DshConnectionState? muxState}) => RemoteConnection(
    host: host,
    client: client,
    muxState: muxState ?? this.muxState,
  );
}

/// 测试可覆盖：注入假的连接工厂。
final dshConnectProvider = Provider<DshClientConnect>((ref) => _defaultConnect);

Future<DshClient> _defaultConnect({
  required Uri baseUri,
  String? token,
  DshCookie? cookie,
  Map<String, String>? headers,
  required Duration readyTimeout,
}) => DshClient.connect(
  baseUri: baseUri,
  token: token,
  cookie: cookie,
  headers: headers ?? const {},
  readyTimeout: readyTimeout,
);

final webHostConnectorProvider = Provider<WebHostConnector>(
  (ref) => WebHostConnector(
    ref.watch(hostStoreProvider),
    connect: ref.watch(dshConnectProvider),
  ),
);

/// 打开当前主机、持有 `DshClient`、跟随 mux 状态。
///
/// 依赖只选 active host 的 `(id, url)`：改名不会重连，换地址一定重连。
class ConnectionController extends AsyncNotifier<RemoteConnection?> {
  @override
  Future<RemoteConnection?> build() async {
    final activeKey = ref.watch(
      hostsProvider.select((s) {
        final h = s.active;
        return h == null ? null : (h.id, h.url);
      }),
    );
    final host = ref.read(hostsProvider).active;
    if (activeKey == null || host == null) return null;

    final connector = ref.watch(webHostConnectorProvider);
    final client = await connector.open(host);
    if (!ref.mounted) {
      await client.close().catchError((_) {});
      return null;
    }
    final connection = RemoteConnection(
      host: host,
      client: client,
      muxState: client.mux.state,
    );
    final states = client.mux.states.listen((muxState) {
      if (!ref.mounted) return;
      final current = state.value;
      if (current == null || !identical(current.client, client)) return;
      if (muxState == DshConnectionState.unauthorized) {
        state = AsyncError(
          const ConnectionFailure(
            ConnectionFailureKind.needsPairing,
            '登录已失效',
            hint: '在主机上重新运行 dsh web，把新的 token 填进来。',
          ),
          StackTrace.current,
        );
      }
      // 其余 mux 状态不写回 AsyncValue：重连/disconnect 不应该让所有依赖
      // connectionProvider 的转录/终端 provider 重建。需要状态横幅的页面
      // 自己订阅 client.mux.states（或 watch 的 ConnectionStateEvent）。
    });
    ref.onDispose(() {
      unawaited(states.cancel());
      unawaited(client.close().catchError((_) {}));
    });
    return connection;
  }

  /// 重新走一遍 cookie/token 连接；失败时由 RootGate 展示错误页。
  void retry() {
    state = const AsyncLoading();
    ref.invalidateSelf();
  }

  /// 前台恢复/网络恢复：只在 mux 退避等待时踢一脚，不重建 client。
  void reconnectNow() {
    final current = state.value;
    if (current != null &&
        current.muxState == DshConnectionState.reconnecting) {
      current.client.mux.reconnect();
    }
  }
}

final connectionProvider =
    AsyncNotifierProvider<ConnectionController, RemoteConnection?>(
      ConnectionController.new,
    );

/// 所有会话共享的 Host `$events` 流；未连接时是空流。
///
/// 后台提醒不依赖某个页面打开会话的转录，直接从这里收全 Host 的
/// `api-session/status`、审批/提问 waterfall 和错误通知。
final hostEventsProvider = Provider<Stream<HostEvent>>((ref) {
  final client = ref.watch(
    connectionProvider.select((state) => state.value?.client),
  );
  return client?.hostEvents ?? Stream<HostEvent>.empty();
});
