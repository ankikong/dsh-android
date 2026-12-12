import 'package:dsh_android/client/host_store.dart';
import 'package:dsh_android/client/web_host.dart';
import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/state/session_selection.dart';
import 'package:dsh_android/state/sessions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const hostA = WebHost(id: 'web-a', name: 'A', url: 'https://a.example.com');
  const hostB = WebHost(id: 'web-b', name: 'B', url: 'https://b.example.com');

  late SharedPreferences prefs;

  Future<void> seedHosts({String activeId = 'web-a'}) async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    await HostStore(
      prefs,
    ).saveHosts(HostsState(hosts: const [hostA, hostB], activeId: activeId));
  }

  ProviderContainer open() {
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('SessionSelectionStore 按主机保存会话 id，null 与损坏值都有明确语义', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = SessionSelectionStore(prefs);
    expect(store.read(), isNull);

    await store.write(
      const SessionSelection(hostId: 'web-a', sessionId: 's-1'),
    );
    expect(store.read()?.hostId, 'web-a');
    expect(store.read()?.sessionId, 's-1');

    await store.write(
      const SessionSelection(hostId: 'web-a', sessionId: null),
    );
    expect(store.read()?.hostId, 'web-a');
    expect(store.read()?.sessionId, isNull);

    await prefs.setString(SessionSelectionStore.key, '{broken');
    expect(store.read(), isNull);
    await prefs.setString(
      SessionSelectionStore.key,
      '{"hostId":"web-a","sessionId":3}',
    );
    expect(store.read(), isNull);
    await prefs.setString(SessionSelectionStore.key, '{"sessionId":"s-1"}');
    expect(store.read(), isNull);
  });

  test('冷启动恢复同一主机的上次会话', () async {
    await seedHosts();
    await SessionSelectionStore(
      prefs,
    ).write(const SessionSelection(hostId: 'web-a', sessionId: 's-1'));
    expect(open().read(selectedSessionProvider), 's-1');
  });

  test('保存的会话属于别的主机时不恢复', () async {
    await seedHosts(activeId: 'web-b');
    await SessionSelectionStore(
      prefs,
    ).write(const SessionSelection(hostId: 'web-a', sessionId: 's-1'));
    expect(open().read(selectedSessionProvider), isNull);
  });

  test('select 后的冷启动仍回到该会话；clear 后冷启动回到首页', () async {
    await seedHosts();
    final current = open();
    current.read(selectedSessionProvider.notifier).select('s-1');
    await pumpEventQueue();
    expect(open().read(selectedSessionProvider), 's-1');

    current.read(selectedSessionProvider.notifier).clear();
    await pumpEventQueue();
    expect(open().read(selectedSessionProvider), isNull);
  });

  test('目录刷新后清掉已不存在的会话，还在的保留', () async {
    await seedHosts();
    final container = open();
    final selection = container.read(selectedSessionProvider.notifier);
    selection.select('s-1');

    selection.dropIfMissing(const ['s-2', 's-3']);
    expect(container.read(selectedSessionProvider), isNull);
    expect(SessionSelectionStore(prefs).read()?.sessionId, isNull);

    selection.select('s-1');
    selection.dropIfMissing(const ['s-1', 's-2']);
    expect(container.read(selectedSessionProvider), 's-1');
  });

  test('切换主机不串用会话；切回保存记录的主机再恢复', () async {
    await seedHosts();
    await SessionSelectionStore(
      prefs,
    ).write(const SessionSelection(hostId: 'web-a', sessionId: 's-a'));
    final container = open();
    expect(container.read(selectedSessionProvider), 's-a');

    await container.read(hostsProvider.notifier).select('web-b');
    expect(container.read(selectedSessionProvider), isNull);

    container.read(selectedSessionProvider.notifier).select('s-b');
    await pumpEventQueue();

    // B 上的选择覆盖了唯一一条记录：切回 A 不会打开 A 的旧会话。
    await container.read(hostsProvider.notifier).select('web-a');
    expect(container.read(selectedSessionProvider), isNull);

    // 再切回 B：恢复 B 的上次会话。
    await container.read(hostsProvider.notifier).select('web-b');
    expect(container.read(selectedSessionProvider), 's-b');
  });
}
