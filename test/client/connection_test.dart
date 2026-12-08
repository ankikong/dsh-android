import 'package:dsh_android/client/connection.dart';
import 'package:dsh_android/client/host_store.dart';
import 'package:dsh_android/client/web_host.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemorySecretStore implements SecretStore {
  final store = <String, String>{};
  @override
  Future<String?> read(String key) async => store[key];
  @override
  Future<void> write(String key, String value) async => store[key] = value;
  @override
  Future<void> delete(String key) async => store.remove(key);
}

const host = WebHost(id: 'web-1', name: '测试', url: 'https://dsh.example.com');

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<
    (HostStore, MemorySecretStore, List<({String? token, DshCookie? cookie})>)
  >
  setup() async {
    final prefs = await SharedPreferences.getInstance();
    final secrets = MemorySecretStore();
    final store = HostStore(prefs, secrets: secrets);
    final calls = <({String? token, DshCookie? cookie})>[];
    return (store, secrets, calls);
  }

  WebHostConnector connector(
    HostStore store,
    List<({String? token, DshCookie? cookie})> calls,
    Object Function() error,
  ) => WebHostConnector(
    store,
    connect:
        ({
          required baseUri,
          token,
          cookie,
          Map<String, String>? headers,
          required readyTimeout,
        }) async {
          calls.add((token: token, cookie: cookie));
          throw error();
        },
  );

  test('没有 token/cookie 时仍尝试匿名连接，失败后报连接失败', () async {
    final (store, _, calls) = await setup();
    final c = connector(store, calls, () => StateError('anonymous failed'));
    await expectLater(c.open(host), throwsA(isA<ConnectionFailure>()));
    expect(calls, hasLength(1));
    expect(calls.single.token, isNull);
    expect(calls.single.cookie, isNull);
  });

  test('token 401 提示重新配对', () async {
    final (store, _, calls) = await setup();
    await store.writeToken(host.id, 't');
    final c = connector(store, calls, () => const DshHttpException(401, 'bad'));
    try {
      await c.open(host);
      fail('should throw');
    } on ConnectionFailure catch (e) {
      expect(e.kind, ConnectionFailureKind.needsPairing);
      expect(e.message, contains('token'));
    }
  });

  test('HTTP 403 映射主机围栏', () async {
    final (store, _, calls) = await setup();
    await store.writeToken(host.id, 't');
    final c = connector(
      store,
      calls,
      () => const DshHttpException(403, 'fence'),
    );
    try {
      await c.open(host);
      fail('should throw');
    } on ConnectionFailure catch (e) {
      expect(e.kind, ConnectionFailureKind.forbidden);
      expect(e.hint, contains('trusted-host'));
    }
  });

  test('HTTP 404 映射地址错误', () async {
    final (store, _, calls) = await setup();
    await store.writeToken(host.id, 't');
    final c = connector(
      store,
      calls,
      () => const DshHttpException(404, 'nope'),
    );
    try {
      await c.open(host);
      fail('should throw');
    } on ConnectionFailure catch (e) {
      expect(e.kind, ConnectionFailureKind.notFound);
    }
  });

  test('网络错误映射 unreachable', () async {
    final (store, _, calls) = await setup();
    await store.writeToken(host.id, 't');
    final c = connector(
      store,
      calls,
      () => const DshTransportException('socket closed'),
    );
    try {
      await c.open(host);
      fail('should throw');
    } on ConnectionFailure catch (e) {
      expect(e.kind, ConnectionFailureKind.unreachable);
    }
  });

  test('cookie 失败后删 cookie 并用 token 重试', () async {
    final (store, secrets, calls) = await setup();
    await store.writeToken(host.id, 't');
    await store.writeCookie(
      host.id,
      DshCookie(
        name: 'dsh-auth-x',
        value: 'v1.x.y',
        authority: host.baseUri.authority,
      ),
    );
    final c = connector(
      store,
      calls,
      () => const DshHttpException(401, 'expired'),
    );
    try {
      await c.open(host);
      fail('should throw');
    } on ConnectionFailure catch (_) {}
    expect(calls.length, 2);
    expect(calls.first.cookie, isNotNull);
    expect(calls.last.token, 't');
    expect(secrets.store.containsKey(WebSecrets.cookieKey(host.id)), isFalse);
  });

  test('cookie 遇到网络错误不再浪费 token 重试', () async {
    final (store, _, calls) = await setup();
    await store.writeToken(host.id, 't');
    await store.writeCookie(
      host.id,
      DshCookie(
        name: 'dsh-auth-x',
        value: 'v1.x.y',
        authority: host.baseUri.authority,
      ),
    );
    final c = connector(
      store,
      calls,
      () => const DshTransportException('offline'),
    );
    try {
      await c.open(host);
      fail('should throw');
    } on ConnectionFailure catch (e) {
      expect(e.kind, ConnectionFailureKind.unreachable);
    }
    expect(calls.length, 1);
  });

  test('允许 http 和空 token', () {
    final input = HostInput.parse(
      address: 'http://192.168.1.20:3080',
      token: '',
    );
    expect(input.baseUri.scheme, 'http');
    expect(input.token, isNull);
  });

  test('自定义 headers 存进 secure storage 并在删除主机时清理', () async {
    final (store, secrets, _) = await setup();
    await store.writeHeaders(host.id, {
      'CF-Access-Client-Id': 'id',
      'X-Env': 'test',
    });
    expect(await store.readHeaders(host.id), {
      'CF-Access-Client-Id': 'id',
      'X-Env': 'test',
    });
    await store.deleteSecrets(host.id);
    expect(await store.readHeaders(host.id), isEmpty);
  });

  test('连接器把安全存储里的自定义 headers 传给 client', () async {
    final (store, _, _) = await setup();
    await store.writeHeaders(host.id, {'CF-Access-Client-Id': 'abc'});
    final seen = <Map<String, String>>[];
    final c = WebHostConnector(
      store,
      connect:
          ({
            required baseUri,
            token,
            cookie,
            Map<String, String>? headers,
            required readyTimeout,
          }) async {
            seen.add(headers ?? const {});
            throw StateError('stop');
          },
    );
    await expectLater(c.open(host), throwsA(isA<ConnectionFailure>()));
    expect(seen.single['CF-Access-Client-Id'], 'abc');
  });
}
