import 'package:dsh_android/client/host_store.dart';
import 'package:dsh_android/client/web_host.dart';
import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_client/dsh_client.dart' show DshCookie;
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  late ProviderContainer container;
  late MemorySecretStore secrets;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    secrets = MemorySecretStore();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        hostStoreProvider.overrideWithValue(HostStore(prefs, secrets: secrets)),
      ],
    );
    addTearDown(container.dispose);
  });

  test('添加两台主机后切换，编辑非活动主机不会抢走 active', () async {
    final controller = container.read(hostsProvider.notifier);
    final a = await controller.add(
      name: 'A',
      baseUri: Uri.parse('https://a.example.com'),
      token: 'token-a',
    );
    final b = await controller.add(
      name: 'B',
      baseUri: Uri.parse('https://b.example.com'),
      token: 'token-b',
    );
    expect(container.read(hostsProvider).activeId, b.id);

    await controller.select(a.id);
    expect(container.read(hostsProvider).activeId, a.id);

    await controller.update(b.copyWith(name: 'B2'));
    expect(container.read(hostsProvider).activeId, a.id);
    expect(container.read(hostsProvider).byId(b.id)?.name, 'B2');
    expect(
      await HostStore(
        await SharedPreferences.getInstance(),
        secrets: secrets,
      ).readToken(b.id),
      'token-b',
    );
    expect(
      await HostStore(
        await SharedPreferences.getInstance(),
        secrets: secrets,
      ).readToken(a.id),
      'token-a',
    );
  });

  test('orderedHosts 当前主机第一，其余按最近使用排序', () {
    final old = WebHost(
      id: 'old',
      name: 'Old',
      url: 'https://old.example.com',
      lastUsedAt: DateTime(2026, 1, 1),
    );
    final recent = WebHost(
      id: 'recent',
      name: 'Recent',
      url: 'https://recent.example.com',
      lastUsedAt: DateTime(2026, 2, 1),
    );
    expect(
      orderedHosts(HostsState(hosts: [old, recent], activeId: 'old'))
          .map((h) => h.id),
      ['old', 'recent'],
    );
    expect(
      orderedHosts(HostsState(hosts: [old, recent], activeId: 'recent'))
          .map((h) => h.id),
      ['recent', 'old'],
    );
  });

  test('删除活动主机会切到剩余主机并清掉它的凭据', () async {
    final controller = container.read(hostsProvider.notifier);
    final a = await controller.add(
      name: 'A',
      baseUri: Uri.parse('https://a.example.com'),
      token: 'token-a',
    );
    final b = await controller.add(
      name: 'B',
      baseUri: Uri.parse('https://b.example.com'),
      token: 'token-b',
    );
    await controller.select(a.id);
    await controller.remove(a.id);
    final state = container.read(hostsProvider);
    expect(state.activeId, b.id);
    expect(state.hosts.map((h) => h.id), [b.id]);
    expect(secrets.store.containsKey(WebSecrets.tokenKey(a.id)), isFalse);
    expect(secrets.store.containsKey(WebSecrets.tokenKey(b.id)), isTrue);
  });

  test('地址变化清旧 cookie，仅改名不清凭据', () async {
    final controller = container.read(hostsProvider.notifier);
    final a = await controller.add(
      name: 'A',
      baseUri: Uri.parse('https://a.example.com'),
      token: 'token-a',
    );
    final store = container.read(hostStoreProvider);
    await store.writeCookie(
      a.id,
      DshCookie(
        name: 'dsh-auth-x',
        value: 'v1.x.y',
        authority: 'a.example.com',
      ),
    );
    await controller.update(a.copyWith(name: 'A2'));
    expect(await store.readCookie(a.id, authority: 'a.example.com'), isNotNull);
    await controller.update(
      a.copyWith(url: 'https://a2.example.com'),
      addressChanged: true,
    );
    expect(await store.readCookie(a.id, authority: 'a.example.com'), isNull);
    expect(await store.readToken(a.id), isNull);
  });
}
