import 'dart:math' as math;

import 'package:dsh_client/dsh_client.dart' show DshLaunchUrl;

/// 一台保存下来的远程 `dsh web`。
///
/// token / cookie 是凭据，只存在 secure storage，不进入这个模型。
class WebHost {
  const WebHost({
    required this.id,
    required this.name,
    required this.url,
    this.lastUsedAt,
  });

  /// `web-<16 hex>`，同时是 secure storage 的命名空间。
  final String id;

  /// 用户给主机起的名字，默认是 host。
  final String name;

  /// 规范化后的 `http(s)://host[:port][/mount]`，无尾斜杠/query/fragment。
  final String url;

  final DateTime? lastUsedAt;

  Uri get baseUri => Uri.parse(url);

  bool get isLoopback => isLoopbackUri(baseUri);

  static bool isLoopbackUri(Uri uri) =>
      const {'127.0.0.1', 'localhost', '::1'}.contains(uri.host);

  /// 地址变了就是另一条连接；改名不需要重连。
  String get connectionKey => url;

  WebHost copyWith({String? name, String? url, DateTime? lastUsedAt}) =>
      WebHost(
        id: id,
        name: name ?? this.name,
        url: url ?? this.url,
        lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'url': url,
    if (lastUsedAt != null) 'lastUsedAt': lastUsedAt!.millisecondsSinceEpoch,
  };

  static WebHost? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final url = raw['url'];
    if (id is! String || id.isEmpty || url is! String) return null;
    final parsed = parseAddress(url);
    if (parsed == null) return null;
    final name = raw['name'];
    final used = raw['lastUsedAt'];
    return WebHost(
      id: id,
      name: name is String && name.trim().isNotEmpty
          ? name.trim()
          : parsed.base.host,
      url: parsed.base.toString(),
      lastUsedAt: used is int
          ? DateTime.fromMillisecondsSinceEpoch(used)
          : null,
    );
  }

  /// 解析用户输入的地址；也接受整行 `dsh web: https://…?token=…`。
  ///
  /// 返回规范化后的 base（只保留 scheme/host/port/path）和输入里携带的
  /// launch token。不是合法 http(s) 地址时返回 null。
  static ({Uri base, String? token})? parseAddress(String raw) {
    var text = raw.trim();
    if (text.toLowerCase().startsWith('dsh web:')) {
      text = text.substring('dsh web:'.length).trim();
    }
    if (text.isEmpty) return null;
    final launch = DshLaunchUrl.tryParse(text);
    final uri = launch?.baseUri ?? Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    if (uri.userInfo.isNotEmpty) return null;
    var path = uri.path;
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    final base = Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.port,
      path: path,
    );
    final token = launch?.token ?? uri.queryParameters['token'];
    return (
      base: base,
      token: token == null || token.trim().isEmpty ? null : token.trim(),
    );
  }

  /// 给人看的简短地址（不带 scheme 的 host）。
  String get shortAddress =>
      baseUri.hasPort && baseUri.port != 443 && baseUri.port != 80
      ? '${baseUri.host}:${baseUri.port}'
      : baseUri.host;

  @override
  bool operator ==(Object other) =>
      other is WebHost &&
      other.id == id &&
      other.name == name &&
      other.url == url &&
      other.lastUsedAt == lastUsedAt;

  @override
  int get hashCode => Object.hash(id, name, url, lastUsedAt);

  static String newId([math.Random? random]) {
    final r = random ?? math.Random.secure();
    final hex = List.generate(
      8,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return 'web-$hex';
  }
}

/// secure storage 的键。
abstract final class WebSecrets {
  static String tokenKey(String hostId) => 'dsh.web.$hostId.token';
  static String cookieKey(String hostId) => 'dsh.web.$hostId.cookie';
  static String headersKey(String hostId) => 'dsh.web.$hostId.headers';
}

/// 把用户输入变成可保存的主机；地址/协议不合法时抛出 [HostInputError]。
class HostInput {
  const HostInput._(this.baseUri, this.token);

  final Uri baseUri;
  final String? token;

  /// 允许 http/https；是否安全由用户和反向代理负责。
  static HostInput parse({required String address, String? token}) {
    final parsed = WebHost.parseAddress(address);
    if (parsed == null) {
      throw const HostInputError('地址无效：请填写 http(s)://主机[:端口][/路径]。');
    }
    final base = parsed.base;
    final merged = (token == null || token.trim().isEmpty)
        ? parsed.token
        : token.trim();
    return HostInput._(base, merged);
  }
}

class HostInputError implements Exception {
  const HostInputError(this.message);
  final String message;
  @override
  String toString() => message;
}
