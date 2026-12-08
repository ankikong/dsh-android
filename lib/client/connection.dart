import 'dart:async';

import 'package:dsh_client/dsh_client.dart';

import 'host_store.dart';
import 'web_host.dart';

/// 可注入的连接工厂。真实实现是 [DshClient.connect]；测试用它注入 fake。
typedef DshClientConnect = Future<DshClient> Function({
  required Uri baseUri,
  String? token,
  DshCookie? cookie,
  Map<String, String>? headers,
  required Duration readyTimeout,
});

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

enum ConnectionFailureKind {
  needsPairing,
  forbidden,
  notFound,
  unreachable,
  timeout,
  server,
  other,
}

/// 连接失败：给用户看的中文文案 + 下一步建议。
class ConnectionFailure implements Exception {
  const ConnectionFailure(this.kind, this.message, {this.hint, this.detail});

  final ConnectionFailureKind kind;
  final String message;
  final String? hint;

  /// 仅用于本地排障（已脱敏），不显示 token/cookie。
  final String? detail;

  bool get needsPairing => kind == ConnectionFailureKind.needsPairing;

  @override
  String toString() => hint == null ? message : '$message（$hint）';
}

/// 打开一台远程 Host：cookie 优先，token 兜底，成功后回写 cookie。
class WebHostConnector {
  WebHostConnector(this._store, {DshClientConnect? connect})
    : _connect = connect ?? _defaultConnect;

  final HostStore _store;
  final DshClientConnect _connect;

  Future<DshClient> open(WebHost host) async {
    final authority = host.baseUri.authority;
    final headers = await _store.readHeaders(host.id);
    final cookie = await _store.readCookie(host.id, authority: authority);
    if (cookie != null) {
      try {
        return await _connect(
          baseUri: host.baseUri,
          cookie: cookie,
          headers: headers,
          readyTimeout: const Duration(seconds: 10),
        );
      } on DshTransportException catch (e) {
        // 网络/DNS/TLS 失败：换 token 也一样连不上，直接报网络问题。
        throw _map(e, token: null);
      } on TimeoutException catch (e) {
        throw _map(e, token: null);
      } catch (_) {
        // cookie 过期/绑定到了别的 authority：删掉后走 token。
        await _store.deleteCookie(host.id);
      }
    }

    final token = (await _store.readToken(host.id))?.trim();
    try {
      // No token/cookie is allowed: the Host may authenticate through a
      // reverse-proxy header, or have auth disabled for a trusted network.
      final client = await _connect(
        baseUri: host.baseUri,
        token: token == null || token.isEmpty ? null : token,
        headers: headers,
        readyTimeout: const Duration(seconds: 20),
      );
      final minted = client.connection.cookie;
      if (minted != null) {
        try {
          await _store.writeCookie(host.id, minted);
        } catch (_) {
          // 连接已经成功；cookie 写入失败只影响下次免 token，不让本次失败。
        }
      }
      return client;
    } catch (e) {
      if (token == null || token.isEmpty) {
        final failure = _map(e, token: null);
        if (failure.kind == ConnectionFailureKind.needsPairing) {
          throw ConnectionFailure(
            ConnectionFailureKind.needsPairing,
            '主机需要登录',
            hint: '填启动 token，或确认自定义 Header 已能通过反向代理认证。',
          );
        }
        throw failure;
      }
      throw _map(e, token: token);
    }
  }

  ConnectionFailure _map(Object error, {required String? token}) {
    if (error is ConnectionFailure) return error;
    if (error is DshHttpException) {
      return switch (error.statusCode) {
        401 => const ConnectionFailure(
          ConnectionFailureKind.needsPairing,
          'token 无效或已过期',
          hint: 'token 只在当前 dsh web 进程有效。重新启动 dsh web，复制新的启动地址。',
        ),
        403 => const ConnectionFailure(
          ConnectionFailureKind.forbidden,
          '主机拒绝了这个地址',
          hint: '确认 dsh web 启动时带 --trusted-host <域名>，反向代理没有改写 Host。',
        ),
        404 => const ConnectionFailure(
          ConnectionFailureKind.notFound,
          '这个地址不是可用的 dsh web',
          hint: '检查域名和路径；dsh web 默认挂在根路径 /。',
        ),
        _ when error.statusCode >= 500 => ConnectionFailure(
          ConnectionFailureKind.server,
          '主机内部错误（HTTP ${error.statusCode}）',
          hint: '查看主机上的 dsh web 日志，稍后重试。',
          detail: _redact(error.toString(), token),
        ),
        _ => ConnectionFailure(
          ConnectionFailureKind.other,
          '连接被拒绝（HTTP ${error.statusCode}）',
          hint: '检查地址、反向代理和 dsh web 配置。',
          detail: _redact(error.toString(), token),
        ),
      };
    }
    if (error is DshTransportException) {
      return ConnectionFailure(
        ConnectionFailureKind.unreachable,
        '无法连接主机',
        hint: '检查网络、域名解析、HTTPS 证书和端口。',
        detail: _redact(error.message, token),
      );
    }
    if (error is TimeoutException) {
      return const ConnectionFailure(
        ConnectionFailureKind.timeout,
        '连接超时',
        hint: '主机可能未启动或网络不稳定；确认 dsh web 正在监听并稍后重试。',
      );
    }
    if (error is DshProtocolException) {
      return ConnectionFailure(
        ConnectionFailureKind.other,
        '主机返回了无法识别的响应',
        hint: '确认地址指向 dsh web，而不是其他 Web 服务。',
        detail: _redact(error.message, token),
      );
    }
    return ConnectionFailure(
      ConnectionFailureKind.other,
      '连接失败',
      hint: '检查地址和主机状态后重试。',
      detail: _redact('$error', token),
    );
  }

  String? _redact(String? text, String? token) {
    if (text == null) return null;
    if (token == null || token.isEmpty) return text;
    return text.replaceAll(token, '<token>');
  }
}
