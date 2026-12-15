import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/state/usage.dart';
import 'package:dsh_android/ui/chat/composer.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences prefs;

Widget wrap(Widget child) => ProviderScope(
  overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  child: MaterialApp(
    theme: buildLightTheme(),
    home: Scaffold(body: child),
  ),
);

Widget composer({
  required bool running,
  PromptMode defaultMode = PromptMode.queue,
}) => Composer(
  sessionId: 's1',
  running: running,
  inboxCount: 0,
  model: null,
  usage: SessionUsage.empty,
  permissionPreset: null,
  agentPreset: null,
  agentPresetLocked: false,
  defaultMode: defaultMode,
);

String? tooltipOf(WidgetTester tester, IconData icon) {
  final tooltip = find.ancestor(
    of: find.byIcon(icon),
    matching: find.byType(Tooltip),
  );
  if (tooltip.evaluate().isEmpty) return null;
  return tester.widget<Tooltip>(tooltip.first).message;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  testWidgets('生成中空输入：主键是停止', (tester) async {
    await tester.pumpWidget(wrap(composer(running: true)));
    expect(find.byIcon(AppIcons.stopGenerating), findsOneWidget);
    expect(find.byIcon(AppIcons.send), findsNothing);
    expect(find.text('生成中 · 输入后可插话或排队'), findsOneWidget);
  });

  testWidgets('生成中输入文字：主键变回发送，排队/插话可切换', (tester) async {
    await tester.pumpWidget(wrap(composer(running: true)));
    await tester.tap(find.text('生成中 · 输入后可插话或排队'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '顺便看下日志');
    await tester.pump();

    expect(find.byIcon(AppIcons.stopGenerating), findsNothing);
    expect(find.byIcon(AppIcons.send), findsOneWidget);
    expect(tooltipOf(tester, AppIcons.send), '排队发送');
    expect(find.text('排队'), findsOneWidget);

    await tester.tap(find.text('排队'));
    await tester.pump();
    expect(find.text('插话'), findsOneWidget);
    expect(tooltipOf(tester, AppIcons.send), '插话发送');
  });

  testWidgets('生成中发送不走停止：未连接时给出失败提示', (tester) async {
    await tester.pumpWidget(wrap(composer(running: true)));
    await tester.tap(find.text('生成中 · 输入后可插话或排队'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '补充一句');
    await tester.pump();

    await tester.tap(find.byIcon(AppIcons.send));
    await tester.pumpAndSettle();
    expect(find.textContaining('发送失败'), findsOneWidget);
  });

  testWidgets('空闲时输入文字：主键是发送', (tester) async {
    await tester.pumpWidget(wrap(composer(running: false)));
    await tester.tap(find.text('给 DSH 发消息…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '你好');
    await tester.pump();

    expect(find.byIcon(AppIcons.send), findsOneWidget);
    expect(tooltipOf(tester, AppIcons.send), '发送');
    expect(find.byIcon(AppIcons.stopGenerating), findsNothing);
  });

  testWidgets('一轮结束后发送方式回到排队', (tester) async {
    await tester.pumpWidget(wrap(composer(running: true)));
    await tester.tap(find.text('生成中 · 输入后可插话或排队'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '插一句');
    await tester.pump();
    await tester.tap(find.text('排队'));
    await tester.pump();
    expect(find.text('插话'), findsOneWidget);

    await tester.pumpWidget(wrap(composer(running: false)));
    await tester.pump();
    await tester.pumpWidget(wrap(composer(running: true)));
    await tester.pump();

    expect(find.text('排队'), findsOneWidget);
    expect(find.text('插话'), findsNothing);
  });

  testWidgets('运行中默认发送方式跟随 Host busyEnter=steer', (tester) async {
    await tester.pumpWidget(
      wrap(composer(running: true, defaultMode: PromptMode.steer)),
    );
    await tester.tap(find.text('生成中 · 输入后可插话或排队'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '补一句');
    await tester.pump();

    expect(find.text('插话'), findsOneWidget);
    expect(tooltipOf(tester, AppIcons.send), '插话发送');

    await tester.tap(find.text('插话'));
    await tester.pump();
    expect(find.text('排队'), findsOneWidget);
    expect(tooltipOf(tester, AppIcons.send), '排队发送');
  });

  testWidgets('一轮结束后回到 Host 默认插话，而不是固定回排队', (tester) async {
    await tester.pumpWidget(
      wrap(composer(running: true, defaultMode: PromptMode.steer)),
    );
    await tester.tap(find.text('生成中 · 输入后可插话或排队'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '插一句');
    await tester.pump();
    await tester.tap(find.text('插话'));
    await tester.pump();
    expect(find.text('排队'), findsOneWidget);

    await tester.pumpWidget(
      wrap(composer(running: false, defaultMode: PromptMode.steer)),
    );
    await tester.pump();
    await tester.pumpWidget(
      wrap(composer(running: true, defaultMode: PromptMode.steer)),
    );
    await tester.pump();

    expect(find.text('插话'), findsOneWidget);
    expect(find.text('排队'), findsNothing);
  });

  testWidgets('运行中 Host 改默认方式：未手切则跟随，手切后保留本轮选择', (tester) async {
    await tester.pumpWidget(
      wrap(composer(running: true, defaultMode: PromptMode.queue)),
    );
    await tester.tap(find.text('生成中 · 输入后可插话或排队'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '补一句');
    await tester.pump();
    expect(find.text('排队'), findsOneWidget);

    await tester.pumpWidget(
      wrap(composer(running: true, defaultMode: PromptMode.steer)),
    );
    await tester.pump();
    expect(find.text('插话'), findsOneWidget);

    await tester.tap(find.text('插话'));
    await tester.pump();
    expect(find.text('排队'), findsOneWidget);

    await tester.pumpWidget(
      wrap(composer(running: true, defaultMode: PromptMode.queue)),
    );
    await tester.pump();
    await tester.pumpWidget(
      wrap(composer(running: true, defaultMode: PromptMode.steer)),
    );
    await tester.pump();
    expect(find.text('排队'), findsOneWidget);
  });

  testWidgets('窄屏 360dp 生成中：发送键不被挤出屏幕', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      wrap(
        Composer(
          sessionId: 's1',
          running: true,
          inboxCount: 2,
          model: const ModelSelection(
            provider: 'deepseek-official',
            model: 'deepseek-v3.2-exp-thinking',
          ),
          usage: const SessionUsage(
            pressureTokens: 25000,
            contextWindow: 100000,
          ),
          permissionPreset: null,
          agentPreset: null,
          agentPresetLocked: false,
          defaultMode: PromptMode.queue,
        ),
      ),
    );
    await tester.tap(find.text('生成中 · 输入后可插话或排队'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '插一句');
    await tester.pump();

    expect(tester.takeException(), isNull);
    final send = tester.getRect(find.byIcon(AppIcons.send));
    expect(send.right, lessThanOrEqualTo(360));
    expect(find.text('插话'), findsNothing);
    expect(find.text('排队'), findsOneWidget);
  });
}
