import 'package:dsh_android/state/hosts.dart';
import 'package:dsh_android/ui/files/files_page.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('dsh/files');

void main() {
  late SharedPreferences prefs;
  late List<String> calls;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    calls = [];
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  void mockChannel({required bool canInstall}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call.method);
          return switch (call.method) {
            'canInstallPackages' => canInstall,
            'openInstallSettings' => true,
            _ => null,
          };
        });
  }

  Widget wrap(Widget child) => ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: MaterialApp(
      theme: buildLightTheme(),
      home: Scaffold(body: child),
    ),
  );

  testWidgets('APK 没有安装权限时先引导去设置，不下载', (tester) async {
    mockChannel(canInstall: false);
    await tester.pumpWidget(
      wrap(
        const BinaryPreview(
          sessionId: 's1',
          path: '/workspace/build/app.apk',
          name: 'app.apk',
          note: null,
          version: 'v1',
        ),
      ),
    );

    expect(find.text('下载并安装'), findsOneWidget);
    expect(find.text('保存到其他目录'), findsOneWidget);
    await tester.tap(find.text('下载并安装'));
    await tester.pumpAndSettle();

    expect(find.text('需要允许安装应用'), findsOneWidget);
    await tester.tap(find.text('去设置'));
    await tester.pumpAndSettle();

    expect(
      calls,
      containsAllInOrder(['canInstallPackages', 'openInstallSettings']),
    );
    expect(find.textContaining('已打开设置'), findsOneWidget);
    expect(calls, isNot(contains('openFile')));
  });

  testWidgets('有安装权限但未连接主机时提示连接，不进入下载', (tester) async {
    mockChannel(canInstall: true);
    await tester.pumpWidget(
      wrap(
        const BinaryPreview(
          sessionId: 's1',
          path: '/workspace/build/app.apk',
          name: 'app.apk',
          note: null,
          version: 'v1',
        ),
      ),
    );

    await tester.tap(find.text('下载并安装'));
    await tester.pumpAndSettle();

    expect(calls, contains('canInstallPackages'));
    expect(find.text('未连接主机，连接后再试。'), findsOneWidget);
    expect(calls, isNot(contains('openFile')));
  });

  testWidgets('普通二进制文件不检查安装权限', (tester) async {
    mockChannel(canInstall: false);
    await tester.pumpWidget(
      wrap(
        const BinaryPreview(
          sessionId: 's1',
          path: '/workspace/build/archive.zip',
          name: 'archive.zip',
          note: null,
          version: 'v1',
        ),
      ),
    );

    expect(find.text('用其他应用打开'), findsOneWidget);
    expect(find.text('保存到其他目录'), findsOneWidget);
    await tester.tap(find.text('用其他应用打开'));
    await tester.pumpAndSettle();

    expect(calls, isNot(contains('canInstallPackages')));
    expect(find.text('未连接主机，连接后再试。'), findsOneWidget);
  });

  testWidgets('保存到其他目录未连接主机时提示连接，不调原生保存', (tester) async {
    mockChannel(canInstall: false);
    await tester.pumpWidget(
      wrap(
        const BinaryPreview(
          sessionId: 's1',
          path: '/workspace/build/archive.zip',
          name: 'archive.zip',
          note: null,
          version: 'v1',
        ),
      ),
    );

    await tester.tap(find.text('保存到其他目录'));
    await tester.pumpAndSettle();

    expect(find.text('未连接主机，连接后再试。'), findsOneWidget);
    expect(calls, isNot(contains('saveFile')));
  });
}
