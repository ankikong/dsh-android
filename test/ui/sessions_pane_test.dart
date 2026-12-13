import 'package:dsh_android/client/web_host.dart';
import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/state/sessions.dart';
import 'package:dsh_android/ui/shell/sessions_drawer.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeSessionsController extends SessionsController {
  FakeSessionsController(this.value);

  final SessionsState value;

  @override
  Future<SessionsState> build() async => value;
}

class FakeSelectedSessionController extends SelectedSessionController {
  FakeSelectedSessionController(this.value);

  final String? value;

  @override
  String? build() => value;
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

SessionSummary blankSession(String id, String cwd) => SessionSummary(
  sessionId: id,
  updatedAt: DateTime(2026, 12, 8),
  running: false,
  blank: true,
  agentAvailable: true,
  cwd: cwd,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const host = WebHost(id: 'web-1', name: '主机', url: 'https://dsh.example.com');
  final defaultState = SessionsState(
    all: [
      session('a', 'Alpha chat', '/home/me/alpha'),
      session('b', 'Beta chat', '/home/me/beta'),
    ],
  );

  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Widget wrap({
    String? selectedId,
    double width = 320,
    ThemeData? theme,
    bool embedded = false,
    SessionsState? state,
  }) => ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      activeHostProvider.overrideWithValue(host),
      sessionsProvider.overrideWith(
        () => FakeSessionsController(state ?? defaultState),
      ),
      selectedSessionProvider.overrideWith(
        () => FakeSelectedSessionController(selectedId),
      ),
    ],
    child: MaterialApp(
      theme: theme ?? buildLightTheme(),
      home: Scaffold(
        body: SizedBox(
          width: width,
          height: 800,
          child: SessionsPane(
            onSessionSelected: (_) {},
            onNewSession: () {},
            embedded: embedded,
          ),
        ),
      ),
    ),
  );

  testWidgets('抽屉面板不创建模糊层，填充始终不透明', (tester) async {
    await tester.pumpWidget(wrap(theme: buildLightTheme(glassBlur: true)));
    await tester.pumpAndSettle();

    expect(find.byType(BackdropFilter), findsNothing);
    final container = tester.widget<Container>(
      find.byKey(const ValueKey('sessions-pane-background')),
    );
    final color = (container.decoration! as BoxDecoration).color!;
    expect(color.a, closeTo(1.0, 0.01));
  });

  testWidgets('大屏常驻侧栏保持 0.72 填充', (tester) async {
    await tester.pumpWidget(wrap(embedded: true));
    await tester.pumpAndSettle();

    expect(find.byType(BackdropFilter), findsNothing);
    final container = tester.widget<Container>(
      find.byKey(const ValueKey('sessions-pane-background')),
    );
    final color = (container.decoration! as BoxDecoration).color!;
    expect(color.a, closeTo(0.72, 0.01));
  });

  testWidgets('空白会话只在当前选中时显示，并置顶', (tester) async {
    final withBlank = SessionsState(
      all: [
        session('a', 'Alpha chat', '/home/me/alpha'),
        blankSession('new', '/home/me/alpha'),
      ],
    );

    await tester.pumpWidget(wrap(selectedId: 'a', state: withBlank));
    await tester.pumpAndSettle();
    expect(find.text('新会话'), findsNothing);
    expect(find.text('Alpha chat'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(SessionsPane)),
    );
    container.read(selectedSessionProvider.notifier).select('new');
    await tester.pumpAndSettle();
    expect(find.text('新会话'), findsOneWidget);
    expect(find.text('Alpha chat'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('新会话')).dy,
      lessThan(tester.getTopLeft(find.text('Alpha chat')).dy),
    );
  });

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

  testWidgets('目录筛选默认跟随当前会话，手动选择后固定并可恢复', (tester) async {
    await tester.pumpWidget(wrap(selectedId: 'a'));
    await tester.pumpAndSettle();
    expect(find.text('alpha'), findsOneWidget); // filter row label
    expect(find.text('Alpha chat'), findsOneWidget);
    expect(find.text('Beta chat'), findsNothing);

    await tester.tap(find.text('alpha'));
    await tester.pumpAndSettle();
    expect(find.text('跟随当前会话'), findsOneWidget);

    await tester.tap(find.text('全部目录'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha chat'), findsOneWidget);
    expect(find.text('Beta chat'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(SessionsPane)),
    );
    container.read(selectedSessionProvider.notifier).select('b');
    await tester.pumpAndSettle();
    expect(find.text('全部目录'), findsOneWidget);
    expect(find.text('Alpha chat'), findsOneWidget);
    expect(find.text('Beta chat'), findsOneWidget);

    // 手动选 alpha 后固定：即使当前会话换成 beta，列表仍只显示 alpha。
    await tester.tap(find.text('全部目录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('alpha'));
    await tester.pumpAndSettle();
    expect(find.text('Beta chat'), findsNothing);
    container.read(selectedSessionProvider.notifier).select('b');
    await tester.pumpAndSettle();
    expect(find.text('Alpha chat'), findsOneWidget);
    expect(find.text('Beta chat'), findsNothing);

    // 选「跟随当前会话」恢复默认，重新按 beta 过滤。
    await tester.tap(find.text('alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('跟随当前会话'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha chat'), findsNothing);
    expect(find.text('Beta chat'), findsOneWidget);
  });

  testWidgets('新建会话/已归档/设置在底部同一行', (tester) async {
    // 320dp 屏幕的抽屉宽 = 320 - 56 = 264，按最窄的常见宽度验证不溢出。
    await tester.pumpWidget(wrap(width: 264));
    await tester.pumpAndSettle();

    final newSession = find.text('新建会话');
    final archive = find.byIcon(AppIcons.archive);
    final settings = find.byIcon(AppIcons.settings);
    expect(newSession, findsOneWidget);
    expect(archive, findsOneWidget);
    expect(settings, findsOneWidget);
    final newY = tester.getCenter(newSession).dy;
    final archiveY = tester.getCenter(archive).dy;
    final settingsY = tester.getCenter(settings).dy;
    expect((newY - archiveY).abs(), lessThan(1));
    expect((archiveY - settingsY).abs(), lessThan(1));

    await tester.tap(archive);
    await tester.pumpAndSettle();
    expect(find.byIcon(AppIcons.unarchive), findsOneWidget);
    expect(find.byTooltip('返回最近会话'), findsOneWidget);
    await tester.tap(find.byIcon(AppIcons.unarchive));
    await tester.pumpAndSettle();
    expect(find.byIcon(AppIcons.archive), findsOneWidget);
  });
}
