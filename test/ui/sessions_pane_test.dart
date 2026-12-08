import 'package:dsh_android/client/web_host.dart';
import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/state/sessions.dart';
import 'package:dsh_android/ui/shell/sessions_drawer.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSessionsController extends SessionsController {
  FakeSessionsController(this.value);

  final SessionsState value;

  @override
  Future<SessionsState> build() async => value;
}

SessionSummary session(String id, String title, String cwd) => SessionSummary(
  sessionId: id,
  updatedAt: DateTime(2026, 12, 8),
  running: false,
  blank: false,
  agentAvailable: true,
  cwd: cwd,
  projections: SessionProjections(0, {'title': title}),
);

void main() {
  const host = WebHost(id: 'web-1', name: '主机', url: 'https://dsh.example.com');
  final state = SessionsState(
    all: [
      session('a', 'Alpha chat', '/home/me/alpha'),
      session('b', 'Beta chat', '/home/me/beta'),
    ],
  );

  Widget wrap() => ProviderScope(
    overrides: [
      activeHostProvider.overrideWithValue(host),
      sessionsProvider.overrideWith(() => FakeSessionsController(state)),
    ],
    child: MaterialApp(
      theme: buildLightTheme(),
      home: Scaffold(
        body: SizedBox(
          width: 320,
          height: 800,
          child: SessionsPane(onSessionSelected: (_) {}, onNewSession: () {}),
        ),
      ),
    ),
  );

  testWidgets('目录筛选行打开后可按目录缩小列表', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    expect(find.text('全部目录'), findsOneWidget);
    expect(find.text('Alpha chat'), findsOneWidget);
    expect(find.text('Beta chat'), findsOneWidget);

    await tester.tap(find.text('全部目录'));
    await tester.pumpAndSettle();
    expect(find.text('按目录筛选'), findsOneWidget);
    expect(find.text('alpha'), findsOneWidget);
    expect(find.text('beta'), findsOneWidget);

    await tester.tap(find.text('alpha'));
    await tester.pumpAndSettle();
    expect(find.text('alpha'), findsOneWidget); // filter row label
    expect(find.text('Alpha chat'), findsOneWidget);
    expect(find.text('Beta chat'), findsNothing);

    await tester.tap(find.text('alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部目录'));
    await tester.pumpAndSettle();
    expect(find.text('Beta chat'), findsOneWidget);
  });
}
