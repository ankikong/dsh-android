import 'package:dsh_android/client/web_host.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WebHost.parseAddress', () {
    test('规范化 https 地址并去掉尾斜杠', () {
      final parsed = WebHost.parseAddress(' https://dsh.example.com/path/// ');
      expect(parsed, isNotNull);
      expect(parsed!.base.toString(), 'https://dsh.example.com/path');
      expect(parsed.token, isNull);
    });

    test('从 URL query 取 token，base 不保留 query', () {
      final parsed = WebHost.parseAddress(
        'https://dsh.example.com/?token=abc123',
      );
      expect(parsed!.base.toString(), 'https://dsh.example.com');
      expect(parsed.token, 'abc123');
    });

    test('接受 dsh web 整行输出', () {
      final parsed = WebHost.parseAddress(
        'dsh web: http://127.0.0.1:3080/?token=xyz',
      );
      expect(parsed!.base.toString(), 'http://127.0.0.1:3080');
      expect(parsed.token, 'xyz');
    });

    test('拒绝非 http(s) 与带 userinfo 的地址', () {
      expect(WebHost.parseAddress('ftp://example.com'), isNull);
      expect(WebHost.parseAddress('https://user:pass@example.com'), isNull);
      expect(WebHost.parseAddress('not a url'), isNull);
    });
  });

  group('HostInput.parse', () {
    test('远程 http 允许（由用户/反向代理负责安全）', () {
      final input = HostInput.parse(
        address: 'http://dsh.example.com',
        token: 't',
      );
      expect(input.baseUri.scheme, 'http');
    });

    test('loopback http 允许', () {
      final input = HostInput.parse(
        address: 'http://127.0.0.1:3080',
        token: 't',
      );
      expect(input.baseUri.toString(), 'http://127.0.0.1:3080');
      expect(input.token, 't');
    });

    test('token 参数优先于地址里的 token', () {
      final input = HostInput.parse(
        address: 'https://dsh.example.com?token=old',
        token: 'new',
      );
      expect(input.token, 'new');
    });
  });
}
