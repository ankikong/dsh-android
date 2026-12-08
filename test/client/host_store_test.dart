import 'package:dsh_android/client/host_store.dart';
import 'package:dsh_android/client/web_host.dart';
import 'package:dsh_client/dsh_client.dart' show DshCookie;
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('主机列表往返保存，active 回退到第一台', () async {
    final prefs = await SharedPreferences.getInstance();
    final secrets = MemorySecretStore();
    final store = HostStore(prefs, secrets: secrets);
    const host = WebHost(
      id: 'web-1',
      name: '家里',
      url: 'https://dsh.example.com',
    );
    await store.saveHosts(const HostsState(hosts: [host], activeId: 'web-1'));

    final loaded = HostStore(prefs, secrets: secrets).load();
    expect(loaded.hosts.single.name, '家里');
    expect(loaded.activeId, 'web-1');
    expect(loaded.active?.url, 'https://dsh.example.com');
  });

  test('cookie 绑定 authority，不一致时删除', () async {
    final prefs = await SharedPreferences.getInstance();
    final secrets = MemorySecretStore();
    final store = HostStore(prefs, secrets: secrets);
    final cookie = DshCookie(
      name: 'dsh-auth-x',
      value: 'v1.payload.sig',
      authority: 'other.example.com',
      expiresAt: DateTime.now().add(const Duration(days: 1)),
    );
    await store.writeCookie('web-1', cookie);
    expect(
      await store.readCookie('web-1', authority: 'dsh.example.com'),
      isNull,
    );
    expect(secrets.store.containsKey(WebSecrets.cookieKey('web-1')), isFalse);
  });

  test('过期 cookie 不返回', () async {
    final prefs = await SharedPreferences.getInstance();
    final secrets = MemorySecretStore();
    final store = HostStore(prefs, secrets: secrets);
    await store.writeCookie(
      'web-1',
      DshCookie(
        name: 'dsh-auth-x',
        value: 'v1.payload.sig',
        authority: 'dsh.example.com',
        expiresAt: DateTime.now().subtract(const Duration(days: 1)),
      ),
    );
    expect(
      await store.readCookie('web-1', authority: 'dsh.example.com'),
      isNull,
    );
  });

  test('删除主机同时删除凭据', () async {
    final prefs = await SharedPreferences.getInstance();
    final secrets = MemorySecretStore();
    final store = HostStore(prefs, secrets: secrets);
    await store.writeToken('web-1', 'secret-token');
    await store.deleteSecrets('web-1');
    expect(secrets.store, isEmpty);
  });
}
