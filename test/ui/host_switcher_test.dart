import 'package:dsh_android/client/host_store.dart';
import 'package:dsh_android/client/web_host.dart';
import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/ui/common/sheet_list.dart';
import 'package:dsh_android/ui/hosts/connection_pages.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeHostsController extends HostsController {
  FakeHostsController(this.value);

  final HostsState value;
  String? selectedId;

  @override
  HostsState build() => value;

  @override
  Future<void> select(String id) async {
    selectedId = id;
  }
}

WebHost host(String id, String name, int day) => WebHost(
  id: id,
  name: name,
  url: 'https://$id.example.com',
  lastUsedAt: DateTime(2026, 1, day),
);

void main() {
  final hosts = [for (var i = 1; i <= 6; i++) host('h$i', '主机 $i', 7 - i)];
  final state = HostsState(hosts: hosts, activeId: 'h1');

  testWidgets('主机多时切换弹层限高并可滚动，不出现溢出', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final controller = FakeHostsController(state);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [hostsProvider.overrideWith(() => controller)],
        child: MaterialApp(
          theme: buildLightTheme(),
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showHostSwitcher(context, ref),
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('切换主机'), findsOneWidget);
    expect(find.text('6 台'), findsOneWidget);
    expect(
      tester.getSize(find.byType(ListSheet)).height,
      lessThanOrEqualTo(800 * 0.7),
    );

    await tester.scrollUntilVisible(
      find.text('主机 6'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('主机 6'));
    await tester.pumpAndSettle();

    expect(controller.selectedId, 'h6');
  });
}
