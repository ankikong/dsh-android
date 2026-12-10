import 'package:dsh_android/state/usage.dart';
import 'package:dsh_android/ui/chat/permission_sheet.dart';
import 'package:dsh_android/ui/chat/usage_sheet.dart';
import 'package:dsh_android/ui/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('上下文圆环显示百分比并可点击', (tester) async {
    var tapped = false;
    const usage = SessionUsage(
      pressureTokens: 250,
      projectedTokens: 250,
      contextWindow: 1000,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(
          body: ContextRing(usage: usage, onTap: () => tapped = true),
        ),
      ),
    );
    expect(find.text('25%'), findsOneWidget);
    await tester.tap(find.text('25%'));
    expect(tapped, isTrue);
  });

  testWidgets('权限 chip 显示中文名', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(
          body: PermissionChip(preset: 'danger-full-access', onTap: () {}),
        ),
      ),
    );
    expect(find.text('完全权限'), findsOneWidget);
  });

  testWidgets('用量弹层显示未缓存输入与缓存命中率', (tester) async {
    const usage = SessionUsage(
      uncachedInput: 20,
      cacheRead: 180,
      cacheWrite: 10,
      output: 8,
      pressureTokens: 250,
      projectedTokens: 250,
      contextWindow: 1000,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showUsageSheet(context, usage: usage),
              child: const Text('打开用量'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开用量'));
    await tester.pumpAndSettle();

    expect(find.text('未缓存输入'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    expect(find.text('缓存命中'), findsOneWidget);
    expect(find.text('86%'), findsOneWidget);
    expect(find.text('缓存写入'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
  });
}
