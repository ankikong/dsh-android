import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/ui/settings/notifications_page.dart';
import 'package:dsh_android/ui/settings/settings_page.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('dsh/notifications');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;
  var permissionGranted = true;

  setUp(() {
    calls = [];
    permissionGranted = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'areNotificationsEnabled' => permissionGranted,
            'requestPermission' => permissionGranted,
            'openNotificationSettings' => true,
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  Future<SharedPreferences> pump(
    WidgetTester tester, {
    Map<String, Object> values = const {},
    Widget home = const NotificationsPage(),
  }) async {
    tester.view.physicalSize = const Size(1200, 4200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues(values);
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(theme: buildLightTheme(), home: home),
      ),
    );
    await tester.pumpAndSettle();
    return prefs;
  }

  SwitchListTile switchTile(WidgetTester tester, String title) =>
      tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, title));

  testWidgets('通知页显示总开关、四类提醒内容、提醒方式和保活', (tester) async {
    await pump(
      tester,
      values: {'notifications.enabled': true, 'notifications.keepAlive': true},
    );

    expect(find.text('允许通知'), findsOneWidget);
    expect(switchTile(tester, '允许通知').value, isTrue);
    for (final title in ['需要确认', '需要回答', '任务失败', '任务结束', '状态栏保活']) {
      expect(find.text(title), findsOneWidget);
      expect(switchTile(tester, title).value, isTrue);
    }
    expect(find.text('铃声'), findsNothing);
    expect(find.text('震动'), findsNothing);
    expect(find.textContaining('由系统通知设置控制'), findsOneWidget);
    expect(find.text('发送测试提醒'), findsOneWidget);
    expect(find.text('系统通知设置'), findsOneWidget);
  });

  testWidgets('总开关关闭时子开关禁用，避免误以为已经生效', (tester) async {
    await pump(tester);

    expect(switchTile(tester, '允许通知').value, isFalse);
    for (final title in ['需要确认', '需要回答', '任务失败', '任务结束', '状态栏保活']) {
      expect(switchTile(tester, title).onChanged, isNull);
    }
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, '发送测试提醒'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('切换分类会写回偏好', (tester) async {
    final prefs = await pump(tester, values: {'notifications.enabled': true});

    await tester.ensureVisible(find.text('需要回答'));
    await tester.tap(find.widgetWithText(SwitchListTile, '需要回答'));
    await tester.pumpAndSettle();
    expect(prefs.getBool('notifications.questions'), isFalse);
    expect(switchTile(tester, '需要回答').value, isFalse);

    await tester.ensureVisible(find.text('任务结束'));
    await tester.tap(find.widgetWithText(SwitchListTile, '任务结束'));
    await tester.pumpAndSettle();
    expect(prefs.getBool('notifications.turnEnd'), isFalse);
    expect(switchTile(tester, '任务结束').value, isFalse);
  });

  testWidgets('所有提醒内容都关闭时提示不会发送任何通知', (tester) async {
    await pump(
      tester,
      values: {
        'notifications.enabled': true,
        'notifications.approvals': false,
        'notifications.questions': false,
        'notifications.errors': false,
        'notifications.turnEnd': false,
      },
    );

    expect(find.text('所有提醒内容都关闭时不会发送任何通知。'), findsOneWidget);
  });

  testWidgets('系统通知被关闭时显示提示条，可跳到系统设置', (tester) async {
    permissionGranted = false;
    await pump(tester, values: {'notifications.enabled': true});

    expect(find.text('系统通知已关闭'), findsOneWidget);
    await tester.ensureVisible(find.text('去设置'));
    await tester.tap(find.text('去设置'));
    await tester.pumpAndSettle();
    expect(
      calls.map((call) => call.method),
      contains('openNotificationSettings'),
    );
  });

  testWidgets('拒绝权限时总开关保持关闭并给出下一步', (tester) async {
    permissionGranted = false;
    await pump(tester);

    await tester.tap(find.widgetWithText(SwitchListTile, '允许通知'));
    await tester.pumpAndSettle();
    expect(switchTile(tester, '允许通知').value, isFalse);
    expect(find.text('通知权限未授予，请到系统设置里允许通知'), findsOneWidget);

    // 再次开启并授权后，旧提示应收掉，总开关打开。
    permissionGranted = true;
    await tester.tap(find.widgetWithText(SwitchListTile, '允许通知'));
    await tester.pumpAndSettle();
    expect(switchTile(tester, '允许通知').value, isTrue);
    expect(find.text('通知权限未授予，请到系统设置里允许通知'), findsNothing);
  });

  testWidgets('测试提醒调用原生通知', (tester) async {
    await pump(tester, values: {'notifications.enabled': true});

    await tester.ensureVisible(find.text('发送测试提醒'));
    await tester.tap(find.text('发送测试提醒'));
    await tester.pumpAndSettle();
    final notify = calls.where((call) => call.method == 'notify').single;
    final args = notify.arguments as Map<Object?, Object?>;
    expect(args['title'], 'DSH 远程');
    expect(args['body'], contains('测试提醒'));
    expect(find.text('已发送测试提醒，可下拉通知栏查看。'), findsOneWidget);
  });

  testWidgets('设置页只保留通知入口，汇总状态并能进入二级页', (tester) async {
    await pump(
      tester,
      values: {'notifications.enabled': true, 'notifications.keepAlive': true},
      home: const SettingsPage(),
    );

    expect(find.text('通知设置'), findsOneWidget);
    expect(find.text('已开启 · 确认/回答/失败/结束 · 保活中'), findsOneWidget);
    expect(find.text('允许通知'), findsNothing);

    await tester.ensureVisible(find.text('通知设置'));
    await tester.tap(find.text('通知设置'));
    await tester.pumpAndSettle();
    expect(find.text('允许通知'), findsOneWidget);
    expect(find.text('需要确认'), findsOneWidget);
  });
}
